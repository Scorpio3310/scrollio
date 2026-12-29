//
//  OpenTargetPayload.swift
//  Mos
//  "打开应用 / 运行脚本 / 打开文件" 动作的持久化结构
//
//  Scrollio added two kinds: a web address, or an address another app opens (mailto:,
//  obsidian://), with "Open Web Address…" (`url`); and a shortcut of the Shortcuts app,
//  by its name, with "Run Shortcut" (`shortcut`). Both are stored as the others are, the
//  address or the name under "path":
//
//      {"path": "https://example.com/docs", "arguments": "", "kind": "url"}
//      {"path": "Make GIF", "arguments": "", "kind": "shortcut"}
//
//  A version without them (1.1.4 and before) cannot read the kind: the binding of a
//  button or key is then kept as stored and runs nothing (`Options.decodeButtonBindings-
//  WithUnknowns`, an app's own buttons likewise), a place of the Shortcut Ring reads as
//  empty, and a settings file leaves both out. Do not rename the kinds.
//

import Foundation

/// 三态枚举: 配置时确定, 持久化保存, 运行时直接派发, 不依赖文件系统启发式.
enum OpenTargetKind: String, Codable {
    /// .app bundle, 通过 NSWorkspace.openApplication 启动 (支持 launch arguments).
    case application
    /// 可执行脚本或二进制, 通过 Process 运行 (支持 argv).
    case script
    /// 普通文件 (PDF / 图片 / 视频 / 文本 / etc.), 通过 NSWorkspace.open 用系统默认 app 打开.
    case file
    /// A web address, or an address another app opens (mailto:, obsidian://…), opened by
    /// the app macOS has for it. `path` holds the address.
    case url
    /// A shortcut of the Shortcuts app, run by its name with the Shortcuts app's own tool
    /// (`shortcuts run`). `path` holds the name.
    case shortcut

    /// The target is a file on disk (an app, a script, a file): showing it looks at the
    /// disk (its name, its icon). An address and a shortcut are no file: nothing on disk
    /// is looked at to show them.
    var isFile: Bool {
        switch self {
        case .application, .script, .file: return true
        case .url, .shortcut: return false
        }
    }
}

/// "打开" 动作的结构化配置.
///
/// 设计目标: 自描述、可 AI 改写、可手编辑.
/// JSON 形态保持扁平, 字段名直白, 不依赖任何编码字符串.
struct OpenTargetPayload: Hashable {

    /// 文件绝对路径 (.app bundle / 脚本 / 任意文件)
    let path: String

    /// .app 的 bundle identifier; 仅 kind=.application 时非 nil.
    /// 运行时优先使用此值解析 App, 即便 .app 被移动到别处也能找到.
    let bundleID: String?

    /// 用户原始输入的参数字符串 (空字符串 = 无参数).
    /// 执行时按 shell 风格 split. 仅 .application / .script 使用; .file 忽略
    /// (NSWorkspace.open 不支持参数).
    let arguments: String

    /// 配置时确定的目标类型. 决定运行时执行路径.
    let kind: OpenTargetKind

    init(path: String, bundleID: String?, arguments: String, kind: OpenTargetKind) {
        self.path = path
        // Normalize 不变量: 只有 .application 才允许有 bundleID, 只有 .application/.script 才使用 arguments.
        // 防 hand-edited / AI rewrite 的非法组合 (e.g. .file 带 args, .script 带 bundleID) 漏到执行层.
        self.bundleID = (kind == .application) ? bundleID : nil
        self.arguments = (kind == .application || kind == .script) ? arguments : ""
        self.kind = kind
    }

    /// "Open Web Address…": `url` to open.
    static func address(_ url: URL) -> OpenTargetPayload {
        return OpenTargetPayload(path: url.absoluteString, bundleID: nil, arguments: "", kind: .url)
    }

    /// "Run Shortcut": the shortcut called `name` in the Shortcuts app.
    static func shortcut(named name: String) -> OpenTargetPayload {
        return OpenTargetPayload(path: name, bundleID: nil, arguments: "", kind: .shortcut)
    }

    /// The address a `.url` target opens; nil for every other kind, and for a stored
    /// address that cannot be opened (none is read: `init(from:)`).
    var address: URL? {
        guard kind == .url, case .address(let url) = Self.reading(typedAddress: path) else { return nil }
        return url
    }

    /// What the target is called in a row, the ring and a toast: an address as
    /// `shownAddress` writes it, a shortcut by its name, a file by its file's name (an app
    /// without ".app"). Nothing on disk is looked at.
    var plainName: String {
        switch kind {
        case .url:
            return address.map(Self.shownAddress) ?? path
        case .shortcut:
            return path
        case .application, .script, .file:
            let file = (path as NSString).lastPathComponent
            let name = kind == .application ? (file as NSString).deletingPathExtension : file
            return name.isEmpty ? path : name
        }
    }

    /// The SF Symbol of an address or a shortcut (no favicon: Scrollio makes no network
    /// request); nil for a file, which shows its icon.
    var symbolName: String? {
        switch kind {
        case .url:
            return Self.symbolName(ofAddress: address)
        case .shortcut:
            return Self.shortcutSymbolName
        case .application, .script, .file:
            return nil
        }
    }

    // MARK: Addresses

    /// The most characters an address or a shortcut's name may have.
    static let maximumLength = 4096

    /// What a typed address is.
    enum TypedAddress: Equatable {
        /// Nothing (or only spaces).
        case empty
        /// An address that can be opened.
        case address(URL)
        /// A file's address (file:): a file is opened with "Open App or File…".
        case file
        /// Not an address that can be opened.
        case invalid
    }

    /// Reads what was typed into "Open Web Address" (and a stored address): spaces and
    /// line breaks around it are dropped; without a scheme it is a web page
    /// ("example.com" and "localhost:3000" are "https://…", `hasScheme`). A web address
    /// (http, https) needs a host. No blank inside, at most `maximumLength` characters.
    /// Pure.
    static func reading(typedAddress typed: String) -> TypedAddress {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .empty }
        guard text.count <= maximumLength,
              !text.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) })
        else { return .invalid }
        let full = hasScheme(text) ? text : "https://" + text
        guard let url = URL(string: full), let scheme = url.scheme?.lowercased(), !scheme.isEmpty else { return .invalid }
        if scheme == "file" {
            return .file
        }
        // Something after the scheme.
        guard full.count > scheme.count + 1 else { return .invalid }
        if scheme == "http" || scheme == "https" {
            guard let host = url.host, !host.isEmpty else { return .invalid }
        }
        return .address(url)
    }

    /// The schemes whose address may be a number alone (a call or a message to it).
    private static let numberSchemes: Set<String> = ["tel", "sms", "facetime", "facetime-audio"]

    /// The address `typed` opens when it is one as it stands: with a scheme, or with a dot in
    /// the name of the site and something at both sides of it. "exam" opens "https://exam" for
    /// someone who confirms it; for someone who left it there it is half of "example.com".
    static func complete(typedAddress typed: String) -> URL? {
        guard case .address(let url) = reading(typedAddress: typed) else { return nil }
        if hasScheme(typed.trimmingCharacters(in: .whitespacesAndNewlines)) { return url }
        let parts = (url.host ?? "").split(separator: ".", omittingEmptySubsequences: false)
        return parts.count > 1 && parts.allSatisfy { !$0.isEmpty } ? url : nil
    }

    /// Whether `text` begins with a scheme ("mailto:", "obsidian:",
    /// "x-apple.systempreferences:"): a letter, then letters, digits, "+", "-" and "."
    /// before the first ":" (RFC 3986), and after it no port's number: "localhost:3000"
    /// and "example.com:8080/docs" are a host with its port. A telephone number is no port:
    /// "tel:5551234" (`numberSchemes`). Pure.
    static func hasScheme(_ text: String) -> Bool {
        guard let colon = text.firstIndex(of: ":") else { return false }
        let scheme = text[..<colon]
        guard let first = scheme.unicodeScalars.first, CharacterSet.letters.contains(first), first.isASCII,
              scheme.unicodeScalars.allSatisfy({ $0.isASCII && (CharacterSet.alphanumerics.contains($0) || "+-.".unicodeScalars.contains($0)) })
        else { return false }
        if numberSchemes.contains(scheme.lowercased()) { return true }
        // "localhost:3000", "localhost:3000/page": a port.
        let rest = text[text.index(after: colon)...]
        let port = rest.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        if !port.isEmpty, port.allSatisfy({ $0.isASCII && $0.isNumber }) {
            return false
        }
        return true
    }

    /// An address as a row shows it: a web page without its scheme, "www." and a slash at
    /// the end ("example.com/docs"), an e-mail address without "mailto:", anything else
    /// whole. Pure.
    static func shownAddress(_ url: URL) -> String {
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "http" || scheme == "https", let host = url.host, !host.isEmpty {
            var shown = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
            if let port = url.port {
                shown += ":\(port)"
            }
            let path = url.path
            if !path.isEmpty, path != "/" {
                shown += path.hasSuffix("/") ? String(path.dropLast()) : path
            }
            return shown
        }
        if scheme == "mailto" {
            let address = url.absoluteString.dropFirst("mailto:".count).prefix { $0 != "?" }
            if !address.isEmpty {
                return String(address).removingPercentEncoding ?? String(address)
            }
        }
        return url.absoluteString
    }

    /// A web page's symbol, an e-mail address's, a link for every other address.
    static func symbolName(ofAddress url: URL?) -> String {
        switch url?.scheme?.lowercased() {
        case "http"?, "https"?: return "globe"
        case "mailto"?: return "envelope"
        default: return "link"
        }
    }

    // MARK: Shortcuts

    /// The symbol of a shortcut of the Shortcuts app.
    static let shortcutSymbolName = "square.2.layers.3d"

    /// Whether `name` can be a shortcut's name: something that is not blank, without a
    /// line break, another control character or one that turns the direction of a text
    /// around, at most `maximumLength` characters. (Not `CharacterSet.controlCharacters`:
    /// that holds the joiner inside an emoji too, and "👩‍💻 Work" was no name.) Pure.
    static func isShortcutName(_ name: String) -> Bool {
        return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && name.count <= maximumLength
            && !name.unicodeScalars.contains { scalar in
                scalar.properties.generalCategory == .control || CharacterSet.newlines.contains(scalar)
                    || (0x202A...0x202E).contains(scalar.value) || (0x2066...0x2069).contains(scalar.value)
            }
    }
}

// MARK: - Codable 兼容旧数据
//
// 旧版本写入字段是 `isApplication: Bool`. 新版用 `kind: OpenTargetKind` 三态.
// 解码时优先读 kind, 缺失则 fallback 读 isApplication (true → .application, false → .script).
// 编码只写 kind (不再保留 isApplication, 避免新数据双写造成歧义).
extension OpenTargetPayload: Codable {

    private enum CodingKeys: String, CodingKey {
        case path, bundleID, arguments, kind
        case isApplication  // legacy, decode only
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawPath = try c.decode(String.self, forKey: .path)
        let rawBundleID = try c.decodeIfPresent(String.self, forKey: .bundleID)
        let rawArguments = try c.decode(String.self, forKey: .arguments)
        let resolvedKind: OpenTargetKind
        if let k = try c.decodeIfPresent(OpenTargetKind.self, forKey: .kind) {
            resolvedKind = k
        } else if let isApp = try c.decodeIfPresent(Bool.self, forKey: .isApplication) {
            resolvedKind = isApp ? .application : .script
        } else {
            throw DecodingError.dataCorruptedError(
                forKey: .kind, in: c,
                debugDescription: "OpenTargetPayload requires either 'kind' or legacy 'isApplication'"
            )
        }
        // An address that cannot be opened, or a shortcut without a name, is no target
        // this version can read: the binding is kept as stored (Buttons) or left out (a
        // settings file), as one of a kind it does not know.
        switch resolvedKind {
        case .url:
            guard case .address = Self.reading(typedAddress: rawPath) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .path, in: c, debugDescription: "OpenTargetPayload of kind 'url' holds no address that can be opened"
                )
            }
        case .shortcut:
            guard Self.isShortcutName(rawPath) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .path, in: c, debugDescription: "OpenTargetPayload of kind 'shortcut' holds no shortcut's name"
                )
            }
        case .application, .script, .file:
            break
        }
        // 走主 init 让不变量 normalize 一次 (.file 强制清空 args/bundleID, .script 强制清空 bundleID).
        self.init(path: rawPath, bundleID: rawBundleID, arguments: rawArguments, kind: resolvedKind)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(path, forKey: .path)
        try c.encodeIfPresent(bundleID, forKey: .bundleID)
        try c.encode(arguments, forKey: .arguments)
        try c.encode(kind, forKey: .kind)
    }
}

/// shell 风格参数切分.
///
/// 规则:
/// - Splits on spaces and tabs (`CharacterSet.whitespaces`); a line break does not split, it
///   stays inside the argument
/// - 双引号包裹的部分原样保留 (引号本身不进入结果)
/// - Single quotes work the same way, and everything between them is taken as it is (a
///   backslash too), as in a shell: `--name='My File'` is one argument. A single quote that
///   has no partner after it is an ordinary character (`it's` stays `it's`), and so is one
///   inside double quotes.
/// - 反斜杠转义紧随其后的下一个字符 (不论是否在引号内)
/// - 末尾未闭合的引号: 视作 EOF 自动闭合, 不抛错
///
/// 例: `--port=3000 "with space" \"escaped\"` → `["--port=3000", "with space", "\"escaped\""]`
enum ArgumentSplitter {

    static func split(_ raw: String) -> [String] {
        var args: [String] = []
        var current = ""
        var inQuotes = false
        let scalars = Array(raw.unicodeScalars)
        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            index += 1
            // 反斜杠转义: 下一字符原样追加
            if scalar == "\\" {
                if index < scalars.count {
                    current.unicodeScalars.append(scalars[index])
                    index += 1
                }
                continue
            }
            // 双引号: 切换状态, 引号本身不进入结果
            if scalar == "\"" {
                inQuotes.toggle()
                continue
            }
            // A single quote with a partner: everything up to the partner, as it is.
            if scalar == "'", !inQuotes,
               let closing = scalars[index...].firstIndex(of: "'") {
                current.unicodeScalars.append(contentsOf: scalars[index..<closing])
                index = closing + 1
                continue
            }
            // 引号外的空白: 切分边界
            if !inQuotes && CharacterSet.whitespaces.contains(scalar) {
                if !current.isEmpty {
                    args.append(current)
                    current = ""
                }
                continue
            }
            current.unicodeScalars.append(scalar)
        }
        if !current.isEmpty {
            args.append(current)
        }
        return args
    }
}
