import Cocoa
import FlutterMacOS
import Carbon
import ApplicationServices

public final class SmartKeyboardWindowsPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private struct CapturedKey {
    let keyCode: CGKeyCode
    let shift: Bool
  }

  private struct Token {
    var id: Int
    var source: String
    var candidate: String
    var sourceLanguage: String
    var targetPID: pid_t
    var delimiterKeyCode: CGKeyCode?
    var createdAt: Date
    var likelyWrong: Bool
  }

  private static var retainedInstance: SmartKeyboardWindowsPlugin?

  private var eventSink: FlutterEventSink?
  private var eventTap: CFMachPort?
  private var runLoopSource: CFRunLoopSource?
  private var currentKeys: [CapturedKey] = []
  private var currentLanguage: String = ""
  private var currentTargetPID: pid_t = 0
  private var lastToken: Token?
  private var nextTokenID = 1
  private var monitoring = false

  private let commonEnglishWords: Set<String> = [
    "a", "about", "after", "again", "all", "also", "am", "an", "and", "any", "are", "as", "at",
    "back", "be", "because", "been", "before", "being", "best", "better", "between", "both", "but", "by",
    "can", "could", "day", "did", "do", "does", "done", "down", "each", "even", "every", "first", "for",
    "from", "get", "give", "go", "good", "great", "had", "has", "have", "he", "hello", "help", "her",
    "here", "high", "him", "his", "home", "how", "i", "if", "in", "into", "is", "it", "its", "just",
    "know", "last", "like", "little", "long", "look", "make", "many", "may", "me", "more", "most", "much",
    "my", "need", "new", "no", "not", "now", "of", "off", "on", "one", "only", "or", "other", "our",
    "out", "over", "people", "please", "right", "same", "say", "see", "she", "should", "so", "some", "still",
    "take", "tell", "than", "thank", "thanks", "that", "the", "their", "them", "then", "there", "these", "they",
    "thing", "think", "this", "time", "to", "today", "too", "up", "use", "very", "want", "was", "way", "we",
    "well", "were", "what", "when", "where", "which", "who", "why", "will", "with", "work", "would", "yes",
    "you", "your"
  ]

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = SmartKeyboardWindowsPlugin()
    retainedInstance = instance

    let methodChannel = FlutterMethodChannel(
      name: "smart_keyboard/windows/methods",
      binaryMessenger: registrar.messenger)
    registrar.addMethodCallDelegate(instance, channel: methodChannel)

    let eventChannel = FlutterEventChannel(
      name: "smart_keyboard/windows/events",
      binaryMessenger: registrar.messenger)
    eventChannel.setStreamHandler(instance)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "startMonitoring":
      result(startMonitoring())
    case "stopMonitoring":
      result(stopMonitoring())
    case "isMonitoring":
      result(monitoring)
    case "acceptSuggestion":
      guard let args = call.arguments as? [String: Any],
            let tokenID = args["tokenId"] as? Int else {
        result(false)
        return
      }
      result(acceptSuggestion(tokenID))
    case "rejectSuggestion":
      guard let args = call.arguments as? [String: Any],
            let tokenID = args["tokenId"] as? Int else {
        result(false)
        return
      }
      result(rejectSuggestion(tokenID))
    case "fixLastToken":
      result(fixLastToken())
    case "fixSelectedText":
      result(fixSelectedText())
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    eventSink = events
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }

  private func startMonitoring() -> Bool {
    if monitoring { return true }

    // Prompt the user for Accessibility permission. macOS may also show the
    // app under Privacy & Security > Input Monitoring depending on OS version.
    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    guard AXIsProcessTrustedWithOptions(options) else { return false }

    let mask = CGEventMask(1) << CGEventType.keyDown.rawValue
    let refcon = Unmanaged.passUnretained(self).toOpaque()
    let callback: CGEventTapCallBack = { _, type, event, userInfo in
      guard let userInfo else { return Unmanaged.passUnretained(event) }
      let plugin = Unmanaged<SmartKeyboardWindowsPlugin>.fromOpaque(userInfo).takeUnretainedValue()

      if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let tap = plugin.eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
        return Unmanaged.passUnretained(event)
      }

      if type == .keyDown {
        plugin.handleKeyDown(event)
      }
      return Unmanaged.passUnretained(event)
    }

    guard let tap = CGEvent.tapCreate(
      tap: .cgSessionEventTap,
      place: .headInsertEventTap,
      options: .listenOnly,
      eventsOfInterest: mask,
      callback: callback,
      userInfo: refcon) else {
      return false
    }

    guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
      return false
    }

    eventTap = tap
    runLoopSource = source
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
    monitoring = true
    return true
  }

  private func stopMonitoring() -> Bool {
    if let source = runLoopSource {
      CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
    }
    if let tap = eventTap {
      CGEvent.tapEnable(tap: tap, enable: false)
      CFMachPortInvalidate(tap)
    }
    eventTap = nil
    runLoopSource = nil
    monitoring = false
    currentKeys.removeAll()
    currentLanguage = ""
    currentTargetPID = 0
    invalidateLastToken()
    return true
  }

  private func handleKeyDown(_ event: CGEvent) {
    guard monitoring else { return }
    if event.getIntegerValueField(.eventSourceUserData) == 0x53414848 { return }

    guard let frontmost = NSWorkspace.shared.frontmostApplication else { return }
    let pid = frontmost.processIdentifier
    if pid == ProcessInfo.processInfo.processIdentifier {
      currentKeys.removeAll()
      currentLanguage = ""
      currentTargetPID = 0
      invalidateLastToken()
      return
    }

    let flags = event.flags
    if flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskAlternate) {
      return
    }

    let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))

    if keyCode == 51 { // backspace
      if !currentKeys.isEmpty {
        currentKeys.removeLast()
      } else {
        invalidateLastToken()
      }
      return
    }

    if keyCode == 49 || keyCode == 36 || keyCode == 48 { // space/return/tab
      finalizeCurrentToken(delimiter: keyCode, targetPID: pid)
      return
    }

    if [53, 117, 115, 119, 116, 121, 123, 124, 125, 126].contains(Int(keyCode)) {
      currentKeys.removeAll()
      currentLanguage = ""
      currentTargetPID = 0
      invalidateLastToken()
      return
    }

    guard isSupportedPrintable(keyCode) else { return }
    let language = activeLanguage()
    guard language == "en" || language == "ar" else {
      currentKeys.removeAll()
      currentLanguage = ""
      currentTargetPID = 0
      invalidateLastToken()
      return
    }

    if currentKeys.isEmpty {
      currentLanguage = language
      currentTargetPID = pid
    } else if currentLanguage != language || currentTargetPID != pid {
      currentKeys.removeAll()
      currentLanguage = language
      currentTargetPID = pid
    }

    currentKeys.append(CapturedKey(keyCode: keyCode, shift: flags.contains(.maskShift)))
  }

  private func finalizeCurrentToken(delimiter: CGKeyCode, targetPID: pid_t) {
    guard !currentKeys.isEmpty else {
      invalidateLastToken()
      return
    }
    let language = currentLanguage
    guard language == "en" || language == "ar" else {
      currentKeys.removeAll()
      return
    }

    let source = language == "en" ? buildEnglish(currentKeys) : buildArabic(currentKeys)
    let candidate = language == "en" ? buildArabic(currentKeys) : buildEnglish(currentKeys)
    currentKeys.removeAll()
    currentLanguage = ""
    currentTargetPID = 0

    guard !source.isEmpty, !candidate.isEmpty else { return }

    if let old = lastToken { emitInvalidated(old.id) }
    let token = Token(
      id: nextTokenID,
      source: source,
      candidate: candidate,
      sourceLanguage: language,
      targetPID: targetPID,
      delimiterKeyCode: delimiter,
      createdAt: Date(),
      likelyWrong: isLikelyWrong(source: source, candidate: candidate, language: language))
    nextTokenID += 1
    lastToken = token
    emitToken(token)
  }

  private func acceptSuggestion(_ tokenID: Int) -> Bool {
    guard let token = lastToken, token.id == tokenID else { return false }
    lastToken = nil
    return apply(token)
  }

  private func rejectSuggestion(_ tokenID: Int) -> Bool {
    guard let token = lastToken, token.id == tokenID else { return false }
    lastToken = nil
    return true
  }

  private func fixLastToken() -> Bool {
    if !currentKeys.isEmpty && currentTargetPID != 0 && (currentLanguage == "en" || currentLanguage == "ar") {
      let language = currentLanguage
      let source = language == "en" ? buildEnglish(currentKeys) : buildArabic(currentKeys)
      let candidate = language == "en" ? buildArabic(currentKeys) : buildEnglish(currentKeys)
      let token = Token(
        id: nextTokenID,
        source: source,
        candidate: candidate,
        sourceLanguage: language,
        targetPID: currentTargetPID,
        delimiterKeyCode: nil,
        createdAt: Date(),
        likelyWrong: true)
      nextTokenID += 1
      currentKeys.removeAll()
      currentLanguage = ""
      currentTargetPID = 0
      invalidateLastToken()
      return apply(token)
    }

    guard let token = lastToken else { return false }
    lastToken = nil
    return apply(token)
  }

  private func fixSelectedText() -> Bool {
    guard let app = NSWorkspace.shared.frontmostApplication else { return false }
    if app.processIdentifier == ProcessInfo.processInfo.processIdentifier { return false }

    // Let the Ctrl+Alt+Space hotkey modifiers come up before sending Cmd+C.
    Thread.sleep(forTimeInterval: 0.08)

    let pasteboard = NSPasteboard.general
    let before = pasteboard.changeCount
    postCommandKey(keyCode: 8) // C

    var source: String?
    for _ in 0..<15 {
      Thread.sleep(forTimeInterval: 0.03)
      if pasteboard.changeCount != before {
        source = pasteboard.string(forType: .string)
        break
      }
    }

    guard let selected = source?.trimmingCharacters(in: .newlines),
          !selected.isEmpty,
          selected.count <= 4000 else {
      return false
    }

    let candidate = containsArabic(selected)
      ? convertArabicTextToEnglish(selected)
      : convertEnglishTextToArabic(selected)
    guard !candidate.isEmpty, candidate != selected else { return false }

    pasteboard.clearContents()
    pasteboard.setString(candidate, forType: .string)
    Thread.sleep(forTimeInterval: 0.04)
    postCommandKey(keyCode: 9) // V
    return true
  }

  private func apply(_ token: Token) -> Bool {
    if Date().timeIntervalSince(token.createdAt) > 30 { return false }
    guard let app = NSRunningApplication(processIdentifier: token.targetPID) else { return false }
    app.activate(options: [.activateIgnoringOtherApps])
    Thread.sleep(forTimeInterval: 0.06)

    let count = token.source.count + (token.delimiterKeyCode == nil ? 0 : 1)
    for _ in 0..<count { postKey(keyCode: 51) }
    typeUnicode(token.candidate)
    if let delimiter = token.delimiterKeyCode { postKey(keyCode: delimiter) }
    return true
  }

  private func postKey(keyCode: CGKeyCode) {
    let source = CGEventSource(stateID: .combinedSessionState)
    let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
    let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
    down?.setIntegerValueField(.eventSourceUserData, value: 0x53414848)
    up?.setIntegerValueField(.eventSourceUserData, value: 0x53414848)
    down?.post(tap: .cghidEventTap)
    up?.post(tap: .cghidEventTap)
  }

  private func postCommandKey(keyCode: CGKeyCode) {
    let source = CGEventSource(stateID: .combinedSessionState)
    let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
    let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
    down?.flags = .maskCommand
    up?.flags = .maskCommand
    down?.setIntegerValueField(.eventSourceUserData, value: 0x53414848)
    up?.setIntegerValueField(.eventSourceUserData, value: 0x53414848)
    down?.post(tap: .cghidEventTap)
    up?.post(tap: .cghidEventTap)
  }

  private func typeUnicode(_ text: String) {
    let utf16 = Array(text.utf16)
    guard !utf16.isEmpty else { return }
    let source = CGEventSource(stateID: .combinedSessionState)
    if let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
       let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) {
      utf16.withUnsafeBufferPointer { buffer in
        guard let base = buffer.baseAddress else { return }
        CGEventKeyboardSetUnicodeString(down, buffer.count, base)
        CGEventKeyboardSetUnicodeString(up, buffer.count, base)
      }
      down.setIntegerValueField(.eventSourceUserData, value: 0x53414848)
      up.setIntegerValueField(.eventSourceUserData, value: 0x53414848)
      down.post(tap: .cghidEventTap)
      up.post(tap: .cghidEventTap)
    }
  }

  private func activeLanguage() -> String {
    let inputSource = TISCopyCurrentKeyboardInputSource().takeRetainedValue()

    if let value = TISGetInputSourceProperty(inputSource, kTISPropertyInputSourceLanguages) {
      let languages = unsafeBitCast(value, to: CFArray.self) as NSArray
      for case let language as String in languages {
        let lower = language.lowercased()
        if lower.hasPrefix("ar") { return "ar" }
        if lower.hasPrefix("en") { return "en" }
      }
    }

    if let value = TISGetInputSourceProperty(inputSource, kTISPropertyInputSourceID) {
      let identifier = (unsafeBitCast(value, to: CFString.self) as String).lowercased()
      if identifier.contains("arabic") { return "ar" }
      if identifier.contains("us") || identifier.contains("british") || identifier.contains("english") { return "en" }
    }
    return "other"
  }

  private func isSupportedPrintable(_ keyCode: CGKeyCode) -> Bool {
    return englishForKey(keyCode, shift: false) != nil
  }

  private func englishForKey(_ code: CGKeyCode, shift: Bool) -> String? {
    let base: String?
    switch Int(code) {
    case 0: base = "a"; case 1: base = "s"; case 2: base = "d"; case 3: base = "f"
    case 4: base = "h"; case 5: base = "g"; case 6: base = "z"; case 7: base = "x"
    case 8: base = "c"; case 9: base = "v"; case 11: base = "b"; case 12: base = "q"
    case 13: base = "w"; case 14: base = "e"; case 15: base = "r"; case 16: base = "y"
    case 17: base = "t"; case 31: base = "o"; case 32: base = "u"; case 34: base = "i"
    case 35: base = "p"; case 37: base = "l"; case 38: base = "j"; case 40: base = "k"
    case 45: base = "n"; case 46: base = "m"
    case 33: return shift ? "{" : "["
    case 30: return shift ? "}" : "]"
    case 41: return shift ? ":" : ";"
    case 39: return shift ? "\"" : "'"
    case 43: return shift ? "<" : ","
    case 47: return shift ? ">" : "."
    case 44: return shift ? "?" : "/"
    case 50: return shift ? "~" : "`"
    default: base = nil
    }
    guard let base else { return nil }
    return shift ? base.uppercased() : base
  }

  private func arabicForKey(_ code: CGKeyCode) -> String? {
    switch Int(code) {
    case 50: return "\u{0630}"
    case 12: return "\u{0636}"; case 13: return "\u{0635}"; case 14: return "\u{062b}"
    case 15: return "\u{0642}"; case 17: return "\u{0641}"; case 16: return "\u{063a}"
    case 32: return "\u{0639}"; case 34: return "\u{0647}"; case 31: return "\u{062e}"
    case 35: return "\u{062d}"; case 33: return "\u{062c}"; case 30: return "\u{062f}"
    case 0: return "\u{0634}"; case 1: return "\u{0633}"; case 2: return "\u{064a}"
    case 3: return "\u{0628}"; case 5: return "\u{0644}"; case 4: return "\u{0627}"
    case 38: return "\u{062a}"; case 40: return "\u{0646}"; case 37: return "\u{0645}"
    case 41: return "\u{0643}"; case 39: return "\u{0637}"; case 6: return "\u{0626}"
    case 7: return "\u{0621}"; case 8: return "\u{0624}"; case 9: return "\u{0631}"
    case 11: return "\u{0644}\u{0627}"; case 45: return "\u{0649}"; case 46: return "\u{0629}"
    case 43: return "\u{0648}"; case 47: return "\u{0632}"; case 44: return "\u{0638}"
    default: return nil
    }
  }

  private func buildEnglish(_ keys: [CapturedKey]) -> String {
    keys.compactMap { englishForKey($0.keyCode, shift: $0.shift) }.joined()
  }

  private func buildArabic(_ keys: [CapturedKey]) -> String {
    keys.compactMap { arabicForKey($0.keyCode) }.joined()
  }

  private func containsArabic(_ text: String) -> Bool {
    text.unicodeScalars.contains { scalar in
      (0x0600...0x06FF).contains(Int(scalar.value)) ||
      (0xFB50...0xFDFF).contains(Int(scalar.value)) ||
      (0xFE70...0xFEFF).contains(Int(scalar.value))
    }
  }

  private func convertEnglishTextToArabic(_ text: String) -> String {
    var result = ""
    for character in text {
      let lower = Character(String(character).lowercased())
      switch lower {
      case "`", "~": result += "\u{0630}"
      case "q": result += "\u{0636}"; case "w": result += "\u{0635}"; case "e": result += "\u{062b}"
      case "r": result += "\u{0642}"; case "t": result += "\u{0641}"; case "y": result += "\u{063a}"
      case "u": result += "\u{0639}"; case "i": result += "\u{0647}"; case "o": result += "\u{062e}"
      case "p": result += "\u{062d}"; case "[", "{": result += "\u{062c}"; case "]", "}": result += "\u{062f}"
      case "a": result += "\u{0634}"; case "s": result += "\u{0633}"; case "d": result += "\u{064a}"
      case "f": result += "\u{0628}"; case "g": result += "\u{0644}"; case "h": result += "\u{0627}"
      case "j": result += "\u{062a}"; case "k": result += "\u{0646}"; case "l": result += "\u{0645}"
      case ";", ":": result += "\u{0643}"; case "'", "\"": result += "\u{0637}"
      case "z": result += "\u{0626}"; case "x": result += "\u{0621}"; case "c": result += "\u{0624}"
      case "v": result += "\u{0631}"; case "b": result += "\u{0644}\u{0627}"; case "n": result += "\u{0649}"
      case "m": result += "\u{0629}"; case ",", "<": result += "\u{0648}"; case ".", ">": result += "\u{0632}"
      case "/", "?": result += "\u{0638}"
      default: result.append(character)
      }
    }
    return result
  }

  private func convertArabicTextToEnglish(_ text: String) -> String {
    var result = ""
    for scalar in text.unicodeScalars {
      switch scalar.value {
      case 0x0630: result += "`"; case 0x0636: result += "q"; case 0x0635: result += "w"
      case 0x062B: result += "e"; case 0x0642: result += "r"; case 0x0641: result += "t"
      case 0x063A: result += "y"; case 0x0639: result += "u"; case 0x0647: result += "i"
      case 0x062E: result += "o"; case 0x062D: result += "p"; case 0x062C: result += "["
      case 0x062F: result += "]"; case 0x0634: result += "a"; case 0x0633: result += "s"
      case 0x064A: result += "d"; case 0x0628: result += "f"; case 0x0644: result += "g"
      case 0x0627: result += "h"; case 0x062A: result += "j"; case 0x0646: result += "k"
      case 0x0645: result += "l"; case 0x0643: result += ";"; case 0x0637: result += "'"
      case 0x0626: result += "z"; case 0x0621: result += "x"; case 0x0624: result += "c"
      case 0x0631: result += "v"; case 0x0649: result += "n"; case 0x0629: result += "m"
      case 0x0648: result += ","; case 0x0632: result += "."; case 0x0638: result += "/"
      case 0xFEFB, 0xFEF7, 0xFEF9, 0xFEF5: result += "b"
      default: result += String(scalar)
      }
    }
    return result
  }

  private func isLikelyWrong(source: String, candidate: String, language: String) -> Bool {
    if source.count < 3 || candidate.count < 2 { return false }
    if language == "en" {
      let word = source.lowercased()
      let lettersOnly = word.allSatisfy { $0 >= "a" && $0 <= "z" }
      if !lettersOnly {
        return word.contains(";") || word.contains("[") || word.contains("]") || word.contains("`")
      }
      if commonEnglishWords.contains(word) { return false }
      let vowels = word.filter { "aeiouy".contains($0) }.count
      var run = 0
      var maxRun = 0
      for c in word {
        if "aeiouy".contains(c) { run = 0 } else { run += 1; maxRun = max(maxRun, run) }
      }
      return vowels == 0 || maxRun >= 4
    }
    if language == "ar" {
      let word = candidate.lowercased()
      let lettersOnly = word.allSatisfy { $0 >= "a" && $0 <= "z" }
      if !lettersOnly { return false }
      if commonEnglishWords.contains(word) { return true }
      let vowels = word.filter { "aeiouy".contains($0) }.count
      var run = 0
      var maxRun = 0
      for c in word {
        if "aeiouy".contains(c) { run = 0 } else { run += 1; maxRun = max(maxRun, run) }
      }
      return word.count >= 4 && vowels > 0 && maxRun <= 3
    }
    return false
  }

  private func emitToken(_ token: Token) {
    eventSink?([
      "type": "token",
      "id": token.id,
      "source": token.source,
      "candidate": token.candidate,
      "sourceLanguage": token.sourceLanguage,
      "targetLanguage": token.sourceLanguage == "en" ? "ar" : "en",
      "likelyWrong": token.likelyWrong
    ])
  }

  private func emitInvalidated(_ tokenID: Int) {
    eventSink?(["type": "invalidated", "id": tokenID])
  }

  private func invalidateLastToken() {
    if let token = lastToken { emitInvalidated(token.id) }
    lastToken = nil
  }
}
