import SwiftUI
import WebKit

/// Pantalla principal: la app (index.html, incluido) dentro de un WKWebView. Funciona sin conexión.
struct ContentView: View {
    @StateObject private var ajustes = Ajustes.shared

    var body: some View {
        RicardoWebView()
            .ignoresSafeArea()
            .background(Color.white)
            .preferredColorScheme(.light) // siempre en claro: la mascota está pensada para fondo blanco
            .sheet(isPresented: $ajustes.abierto) { AjustesView() }
    }
}

/// Clave en UserDefaults donde se guarda una copia del progreso.
private let claveProgreso = "progreso"

struct RicardoWebView: UIViewRepresentable {
    func makeCoordinator() -> Coordinador { Coordinador() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.setURLSchemeHandler(ArchivosLocales(), forURLScheme: "arturo")

        // Copia de seguridad del progreso: la página la recibe al arrancar y nos avisa cada vez que cambia.
        let controlador = WKUserContentController()
        controlador.addUserScript(WKUserScript(
            source: "window.__PROG__ = \(progresoGuardado());",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true))
        controlador.add(context.coordinator, name: "progreso")
        controlador.add(context.coordinator, name: "haptic")
        controlador.addScriptMessageHandler(PuenteNotion(), contentWorld: .page, name: "notion")
        config.userContentController = controlador

        let web = WKWebView(frame: .zero, configuration: config)
        web.overrideUserInterfaceStyle = .light
        web.isOpaque = false
        web.backgroundColor = .white
        web.scrollView.backgroundColor = .white
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.pinchGestureRecognizer?.isEnabled = false
        web.allowsBackForwardNavigationGestures = false
        web.allowsLinkPreview = false
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.load(URLRequest(url: URL(string: "arturo://app/index.html")!))
        Ajustes.shared.web = web
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    /// Devuelve el progreso guardado como JSON válido, o "null" si no hay.
    private func progresoGuardado() -> String {
        guard let texto = UserDefaults.standard.string(forKey: claveProgreso),
              let datos = texto.data(using: .utf8),
              (try? JSONSerialization.jsonObject(with: datos)) is [String: Any]
        else { return "null" }
        return texto
    }

    final class Coordinador: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
        private let aviso = UINotificationFeedbackGenerator()
        private let toque = UIImpactFeedbackGenerator(style: .light)

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            switch message.name {
            case "progreso":
                if let texto = message.body as? String {
                    UserDefaults.standard.set(texto, forKey: claveProgreso)
                }
            case "haptic":
                // Vibración: acierto, fallo o un toque suave al pulsar botones.
                switch message.body as? String {
                case "success": aviso.notificationOccurred(.success)
                case "error": aviso.notificationOccurred(.error)
                default: toque.impactOccurred()
                }
            default:
                break
            }
        }

        /// Los enlaces (vídeos, simulacros) se abren fuera.
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if let url = navigationAction.request.url, url.scheme == "https" || url.scheme == "http" {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url { UIApplication.shared.open(url) }
            return nil
        }
    }
}

/// Sirve los archivos incluidos en la app bajo arturo://app/…
/// (un origen fijo para que el navegador interno conserve el progreso).
final class ArchivosLocales: NSObject, WKURLSchemeHandler {
    private let tipos = ["html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8"]

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else { return }
        var nombre = url.lastPathComponent
        if nombre.isEmpty || nombre == "/" { nombre = "index.html" }
        let base = (nombre as NSString).deletingPathExtension
        let ext = (nombre as NSString).pathExtension
        guard let archivo = Bundle.main.url(forResource: base, withExtension: ext),
              let datos = try? Data(contentsOf: archivo) else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let respuesta = HTTPURLResponse(
            url: url, statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": tipos[ext.lowercased()] ?? "application/octet-stream",
                           "Content-Length": String(datos.count)])!
        urlSchemeTask.didReceive(respuesta)
        urlSchemeTask.didReceive(datos)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}
}
