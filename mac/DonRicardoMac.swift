import AppKit
import SwiftUI
import WebKit

/// App de Mac. No lleva la página dentro: lee `index.html` de tu copia del repo,
/// así que un `git pull` basta para actualizarla. La compila e instala `mac/instalar.sh`.
@main
struct DonRicardoMac: App {
    @NSApplicationDelegateAdaptor(Delegado.self) private var delegado

    var body: some Scene {
        Window("Don Ricardo", id: "principal") {
            VistaMac()
        }
        .defaultSize(width: 1160, height: 820)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Token de Notion…") { Ajustes.shared.abierto = true }
                    .keyboardShortcut(",")
            }
        }
    }
}

final class Delegado: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct VistaMac: View {
    @StateObject private var ajustes = Ajustes.shared

    var body: some View {
        WebMac()
            .frame(minWidth: 420, minHeight: 600)
            .preferredColorScheme(.light)
            .sheet(isPresented: $ajustes.abierto) {
                AjustesView().frame(width: 480, height: 280)
            }
    }
}

/// La carpeta del repo, que apunta el instalador en el Info.plist
enum Repo {
    static let ruta = URL(fileURLWithPath: Bundle.main.object(forInfoDictionaryKey: "RutaRepo") as? String ?? "/")
    static let pagina = ruta.appendingPathComponent("index.html")
    static let formulas = ruta.appendingPathComponent("ios/DonRicardo/tex-svg.js")

    static func fecha() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: pagina.path))?[.modificationDate] as? Date
    }
}

private let claveProgreso = "progreso"

struct WebMac: NSViewRepresentable {
    func makeCoordinator() -> CoordinadorMac { CoordinadorMac() }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.setURLSchemeHandler(ArchivosRepo(), forURLScheme: "arturo")
        let controlador = WKUserContentController()
        controlador.add(context.coordinator, name: "progreso")
        controlador.addScriptMessageHandler(PuenteNotion(), contentWorld: .page, name: "notion")
        config.userContentController = controlador

        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        Ajustes.shared.web = web
        context.coordinator.empezar(web)
        return web
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

final class CoordinadorMac: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    private weak var web: WKWebView?
    private var cargada: Date?
    private var reloj: Timer?

    func empezar(_ web: WKWebView) {
        self.web = web
        cargar()
        // Mira cada pocos segundos si un pull ha cambiado la página
        reloj = Timer.scheduledTimer(timeInterval: 5, target: self, selector: #selector(mirar), userInfo: nil, repeats: true)
    }

    private func cargar() {
        guard let web else { return }
        cargada = Repo.fecha()
        let zona = web.configuration.userContentController
        zona.removeAllUserScripts()
        zona.addUserScript(WKUserScript(source: "window.__PROG__ = \(progresoGuardado());",
                                        injectionTime: .atDocumentStart, forMainFrameOnly: true))
        web.load(URLRequest(url: URL(string: "arturo://app/index.html")!))
    }

    /// Si hay versión nueva, recarga; si estás en mitad de un bloque, espera a que vuelvas al inicio
    @objc private func mirar() {
        guard let nueva = Repo.fecha(), nueva != cargada else { return }
        web?.evaluateJavaScript("typeof S !== 'undefined' && S !== null") { [weak self] enBloque, _ in
            if (enBloque as? Bool) != true { self?.cargar() }
        }
    }

    private func progresoGuardado() -> String {
        guard let texto = UserDefaults.standard.string(forKey: claveProgreso),
              let datos = texto.data(using: .utf8),
              (try? JSONSerialization.jsonObject(with: datos)) is [String: Any]
        else { return "null" }
        return texto
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "progreso", let texto = message.body as? String {
            UserDefaults.standard.set(texto, forKey: claveProgreso)
        }
    }

    /// Los enlaces (vídeos, simulacros) se abren en el navegador
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url, url.scheme == "https" || url.scheme == "http" {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url, url.scheme == "https" || url.scheme == "http" { NSWorkspace.shared.open(url) }
        return nil
    }
}

/// Sirve la página del repo bajo arturo://app/…, con las fórmulas en local para que funcione sin conexión
final class ArchivosRepo: NSObject, WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else { return }
        var datos: Data?
        var tipo = "text/html; charset=utf-8"
        if url.lastPathComponent == "tex-svg.js" {
            datos = try? Data(contentsOf: Repo.formulas)
            tipo = "text/javascript; charset=utf-8"
        } else if let html = try? String(contentsOf: Repo.pagina, encoding: .utf8) {
            datos = Data(html.replacingOccurrences(of: "https://cdnjs.cloudflare.com/ajax/libs/mathjax/3.2.2/es5/tex-svg.js", with: "tex-svg.js").utf8)
        } else {
            datos = Data("<p style='font:16px -apple-system;padding:40px'>No encuentro el repo en \(Repo.ruta.path). Si lo has movido, vuelve a ejecutar mac/instalar.sh desde su carpeta.</p>".utf8)
        }
        guard let datos else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let respuesta = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                        headerFields: ["Content-Type": tipo, "Content-Length": String(datos.count), "Cache-Control": "no-store"])!
        urlSchemeTask.didReceive(respuesta)
        urlSchemeTask.didReceive(datos)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}
}
