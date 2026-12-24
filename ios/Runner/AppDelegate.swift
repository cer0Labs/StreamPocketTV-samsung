import AVFoundation
import Flutter
import Network
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var phone: PhoneChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    phone = PhoneChannel(messenger: engineBridge.applicationRegistrar.messenger())
  }
}

/// Lo que Dart no puede pedirle al iPhone por su cuenta. Los nombres son los mismos que en Android (MainActivity.kt).
final class PhoneChannel {
  private let channel: FlutterMethodChannel
  private let voice = AVSpeechSynthesizer()

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "streampockettv/phone", binaryMessenger: messenger)
    // Que se oiga también con el iPhone en silencio: quien toca «Escuchar» quiere escuchar.
    try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
    channel.setMethodCallHandler { [weak self] call, result in self?.answer(call, result) }
  }

  private func answer(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let text = call.arguments as? String ?? ""
    switch call.method {
    case "network":
      let networks = PhoneNetwork.homeNetworks()
      PhoneNetwork.checkDenied(from: networks.first?.address) { denied in
        result([
          "vpn": false,
          "allowed": !denied,
          "networks": networks.map { ["address": $0.address, "prefix": $0.prefix] as [String: Any] },
        ])
      }
    case "addressFor":
      result(PhoneNetwork.address(for: text))
    case "useWifi":
      // El iPhone manda por la wifi lo que va a la red de casa sin que haga falta pedirlo.
      result(true)
    case "openSettings":
      // Los de la app. Los de la wifi, un iPhone no deja abrirlos.
      open(UIApplication.openSettingsURLString, result)
    case "openPage":
      open(text, result)
    case "share":
      share(text, result)
    case "folder":
      result(folder())
    case "keepAwake":
      UIApplication.shared.isIdleTimerDisabled = call.arguments as? Bool ?? false
      result(nil)
    case "canSpeak":
      result(AVSpeechSynthesisVoice(language: text) != nil)
    case "speak":
      let arguments = call.arguments as? [String: String]
      let speech = AVSpeechUtterance(string: arguments?["text"] ?? "")
      speech.voice = AVSpeechSynthesisVoice(language: arguments?["language"] ?? "")
      speech.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
      voice.stopSpeaking(at: .immediate)
      voice.speak(speech)
      result(true)
    case "hush":
      voice.stopSpeaking(at: .immediate)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func open(_ address: String, _ result: @escaping FlutterResult) {
    guard let url = URL(string: address) else { return result(false) }
    UIApplication.shared.open(url, options: [:]) { result($0) }
  }

  private func share(_ text: String, _ result: @escaping FlutterResult) {
    let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first { $0.isKeyWindow } }.first
    guard let screen = window?.rootViewController else { return result(false) }
    let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
    // En un iPad tiene que salir de algún sitio.
    sheet.popoverPresentationController?.sourceView = screen.view
    sheet.popoverPresentationController?.sourceRect = CGRect(x: screen.view.bounds.midX, y: screen.view.bounds.maxY, width: 0, height: 0)
    screen.present(sheet, animated: true) { result(true) }
  }

  /// La carpeta de la app que no se enseña al usuario.
  private func folder() -> String? {
    let manager = FileManager.default
    guard let folder = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
    try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder.path
  }
}

/// Las direcciones del iPhone en la red de casa.
enum PhoneNetwork {
  /// Las redes privadas en las que está. Los datos móviles (pdp_ip) y las VPN (utun, ipsec) no son de casa.
  static func homeNetworks() -> [(address: String, prefix: Int)] {
    var first: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&first) == 0 else { return [] }
    defer { freeifaddrs(first) }
    var found: [(address: String, prefix: Int)] = []
    var next = first
    while let each = next?.pointee {
      next = each.ifa_next
      let name = String(cString: each.ifa_name)
      guard let address = each.ifa_addr, let mask = each.ifa_netmask, address.pointee.sa_family == UInt8(AF_INET),
        Int32(each.ifa_flags) & (IFF_UP | IFF_LOOPBACK) == IFF_UP,
        !["pdp_ip", "utun", "ipsec"].contains(where: name.hasPrefix)
      else { continue }
      let text = self.text(of: address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr })
      let bits = mask.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
      if isPrivate(text) { found.append((address: text, prefix: bits.nonzeroBitCount)) }
    }
    return found
  }

  /// Si el usuario ha dicho que no a que la app vea los aparatos de su casa. El iPhone no lo cuenta: hay que llamar a uno cualquiera y
  /// mirar por qué no se puede (nota técnica TN3179 de Apple).
  static func checkDenied(from address: String?, _ then: @escaping (Bool) -> Void) {
    guard #available(iOS 14.2, *), let address = address, let dot = address.lastIndex(of: ".") else { return then(false) }
    let router = address[...dot] + (address.hasSuffix(".1") ? "2" : "1")
    let call = NWConnection(host: NWEndpoint.Host(String(router)), port: 8001, using: .tcp)
    var isOver = false
    let finish: (Bool) -> Void = { denied in
      if isOver { return }
      isOver = true
      call.stateUpdateHandler = nil
      call.cancel()
      then(denied)
    }
    call.stateUpdateHandler = { state in
      if case .waiting = state, call.currentPath?.unsatisfiedReason == .localNetworkDenied { finish(true) }
      if case .ready = state { finish(false) }
    }
    call.start(queue: .main)
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { finish(false) }
  }

  /// La dirección con la que `tv` ve al iPhone. Preparar un envío por UDP no envía nada, pero dice por dónde saldría.
  static func address(for tv: String) -> String? {
    var target = sockaddr_in()
    target.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    target.sin_family = sa_family_t(AF_INET)
    target.sin_port = in_port_t(8001).bigEndian
    guard inet_pton(AF_INET, tv, &target.sin_addr) == 1 else { return nil }
    let handle = socket(AF_INET, SOCK_DGRAM, 0)
    guard handle >= 0 else { return nil }
    defer { close(handle) }
    var length = socklen_t(MemoryLayout<sockaddr_in>.size)
    let connected = withUnsafePointer(to: &target) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(handle, $0, length) }
    }
    guard connected == 0 else { return nil }
    var own = sockaddr_in()
    let known = withUnsafeMutablePointer(to: &own) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(handle, $0, &length) }
    }
    return known == 0 ? text(of: own.sin_addr) : nil
  }

  private static func text(of address: in_addr) -> String {
    var address = address
    var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
    inet_ntop(AF_INET, &address, &buffer, socklen_t(INET_ADDRSTRLEN))
    return String(cString: buffer)
  }

  private static func isPrivate(_ address: String) -> Bool {
    let parts = address.split(separator: ".").compactMap { Int($0) }
    guard parts.count == 4 else { return false }
    return parts[0] == 10 || (parts[0] == 172 && (16...31).contains(parts[1])) || (parts[0] == 192 && parts[1] == 168)
  }
}
