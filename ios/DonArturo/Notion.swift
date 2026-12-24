import SwiftUI
import WebKit
import Security

/// Token de Notion en el llavero del dispositivo (este archivo lo comparten la app de iPhone y la de Mac). Es el mismo de Stats (integración «Widget iPhone»).
enum Llavero {
    private static let base: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.aaronespinosa.donarturo",
        kSecAttrAccount as String: "notion-token",
    ]

    static func guardar(_ valor: String) {
        SecItemDelete(base as CFDictionary)
        guard !valor.isEmpty else { return }
        var nuevo = base
        nuevo[kSecValueData as String] = Data(valor.utf8)
        SecItemAdd(nuevo as CFDictionary, nil)
    }

    static func leer() -> String {
        var q = base
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var salida: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &salida) == errSecSuccess, let datos = salida as? Data else { return "" }
        return String(data: datos, encoding: .utf8) ?? ""
    }
}

@MainActor
final class Ajustes: ObservableObject {
    static let shared = Ajustes()
    @Published var abierto = false
    weak var web: WKWebView?

    func guardar(_ token: String) {
        Llavero.guardar(token.trimmingCharacters(in: .whitespacesAndNewlines))
        abierto = false
        web?.evaluateJavaScript("arcSync(); null", completionHandler: nil)
    }
}

struct AjustesView: View {
    @State private var token = Llavero.leer()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("ntn_… o secret_…", text: $token)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                    Button("Guardar y conectar") { Ajustes.shared.guardar(token) }
                } header: {
                    Text("Token de Notion")
                } footer: {
                    Text("El mismo que usas en Stats: integración «Widget iPhone», en notion.so/my-integrations. Se guarda en el llavero de este dispositivo.")
                }
            }
            .navigationTitle("Comeback Arc")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #else
            .formStyle(.grouped)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { Ajustes.shared.abierto = false } }
            }
        }
    }
}

/// Lo que la página pide a Notion: leer días y copia del progreso, escribir un día en «📅 Registro diario»
/// y guardar los aciertos y fallos de cada bloque en «📋 UNED · Respuestas».
final class PuenteNotion: NSObject, WKScriptMessageHandlerWithReply {
    private static let base = "72b1f0ebdeab450193ff0c32dbd59750"
    private static let respuestas = "440df27fd25c8154a6f9cf2df80916dd"

    private struct Fallo: Error { let codigo: String }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) async -> (Any?, String?) {
        guard let texto = message.body as? String,
              let o = (try? JSONSerialization.jsonObject(with: Data(texto.utf8))) as? [String: Any]
        else { return (#"{"error":"peticion"}"#, nil) }
        do {
            var r: [String: Any] = [:]
            switch o["op"] as? String {
            case "leer": r = try await leer(desde: o["desde"] as? String ?? "", hasta: o["hasta"] as? String ?? "")
            case "escribir": try await escribir(o)
            case "registrar": try await registrar(o)
            case "ajustes": await MainActor.run { Ajustes.shared.abierto = true }
            default: throw Fallo(codigo: "peticion")
            }
            let datos = try JSONSerialization.data(withJSONObject: r)
            return (String(data: datos, encoding: .utf8) ?? "{}", nil)
        } catch let f as Fallo {
            return (#"{"error":"\#(f.codigo)"}"#, nil)
        } catch {
            return (#"{"error":"red"}"#, nil)
        }
    }

    private func pedir(_ ruta: String, _ metodo: String, _ cuerpo: [String: Any]) async throws -> [String: Any] {
        let token = Llavero.leer()
        guard !token.isEmpty else { throw Fallo(codigo: "token") }
        var req = URLRequest(url: URL(string: "https://api.notion.com/v1/" + ruta)!)
        req.httpMethod = metodo
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("2022-06-28", forHTTPHeaderField: "Notion-Version")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: cuerpo)
        let (datos, resp) = try await URLSession.shared.data(for: req)
        let codigo = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(codigo) else { throw Fallo(codigo: "http\(codigo)") }
        return (try? JSONSerialization.jsonObject(with: datos)) as? [String: Any] ?? [:]
    }

    private func filas(_ filtros: [[String: Any]], _ limite: Int) async throws -> [[String: Any]] {
        let cuerpo: [String: Any] = [
            "page_size": limite,
            "filter": ["and": filtros],
            "sorts": [["property": "Fecha", "direction": "descending"]],
        ]
        return try await pedir("databases/\(Self.base)/query", "POST", cuerpo)["results"] as? [[String: Any]] ?? []
    }

    private func leer(desde: String, hasta: String) async throws -> [String: Any] {
        let hastaF: [String: Any] = ["property": "Fecha", "date": ["on_or_before": hasta]]
        let semana = try await filas([["property": "Fecha", "date": ["on_or_after": desde]], hastaF], 100)
        let ultima = try await filas([hastaF, ["property": "UNED progreso", "rich_text": ["is_not_empty": true]]], 1)

        var dias: [String: Any] = [:]
        for f in semana {
            guard let id = f["id"] as? String, let p = f["properties"] as? [String: Any],
                  let ini = ((p["Fecha"] as? [String: Any])?["date"] as? [String: Any])?["start"] as? String else { continue }
            let n = (p["UNED bloques"] as? [String: Any])?["number"] as? Double ?? 0
            dias[String(ini.prefix(10))] = ["id": id, "n": Int(n)] as [String: Any]
        }
        var r: [String: Any] = ["dias": dias]
        if let p = ultima.first?["properties"] as? [String: Any],
           let trozos = (p["UNED progreso"] as? [String: Any])?["rich_text"] as? [[String: Any]] {
            r["copia"] = trozos.compactMap { $0["plain_text"] as? String }.joined()
        }
        return r
    }

    private func escribir(_ o: [String: Any]) async throws {
        guard let dia = o["dia"] as? String else { throw Fallo(codigo: "peticion") }
        var p: [String: Any] = [
            "UNED bloques": ["number": o["n"] as? Int ?? 0],
            "UNED total": ["number": o["tot"] as? Int ?? 0],
        ]
        if o["sesion"] as? Bool == true { p["UNED"] = ["checkbox": true] }
        if let copia = o["copia"] as? String {
            // Notion admite 2000 caracteres por trozo
            var resto = Substring(copia), trozos: [[String: Any]] = []
            while !resto.isEmpty {
                trozos.append(["text": ["content": String(resto.prefix(1900))]])
                resto = resto.dropFirst(1900)
            }
            p["UNED progreso"] = ["rich_text": trozos]
        }
        if let id = o["id"] as? String {
            _ = try await pedir("pages/\(id)", "PATCH", ["properties": p])
        } else {
            p["Día"] = ["title": [["text": ["content": dia]]]]
            p["Fecha"] = ["date": ["start": dia]]
            _ = try await pedir("pages", "POST", ["parent": ["database_id": Self.base], "properties": p])
        }
    }

    /// Una fila por bloque o test. `rep`: ya se intentó antes, así que primero mira si llegó a guardarse
    private func registrar(_ o: [String: Any]) async throws {
        func t(_ k: String) -> String { o[k] as? String ?? "" }
        func texto(_ k: String) -> [String: Any] {
            let v = t(k)
            let trozos: [[String: Any]] = v.isEmpty ? [] : [["text": ["content": v]]]
            return ["rich_text": trozos]
        }
        if o["rep"] as? Bool == true {
            let filtro: [String: Any] = ["property": "Clave", "rich_text": ["equals": t("clave")]]
            let r = try await pedir("databases/\(Self.respuestas)/query", "POST", ["page_size": 1, "filter": filtro])
            if let hay = r["results"] as? [[String: Any]], !hay.isEmpty { return }
        }
        var p: [String: Any] = [
            "Sesión": ["title": [["text": ["content": t("sesion")]]]],
            "Fecha": ["date": ["start": t("fecha")]],
            "Materia": ["select": ["name": t("materia")]],
            "Tipo": ["select": ["name": t("tipo")]],
            "Aciertos": ["number": o["ok"] as? Int ?? 0],
            "Fallos": ["number": o["mal"] as? Int ?? 0],
        ]
        p["Tema"] = texto("tema")
        p["Falladas"] = texto("falladas")
        p["Acertadas"] = texto("acertadas")
        p["Clave"] = texto("clave")
        if let n = o["bloque"] as? Int { p["Bloque"] = ["number": n] }
        _ = try await pedir("pages", "POST", ["parent": ["database_id": Self.respuestas], "properties": p])
    }
}
