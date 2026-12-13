import Foundation

struct MemoryReading {
  let used: Double?
  let total: Double?

  init(_ used: JSON, _ total: JSON) {
    self.total = total.number.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
    let limit = self.total ?? .infinity
    self.used = used.number.flatMap { $0.isFinite && $0 >= 0 && $0 <= limit ? $0 : nil }
  }

  var fraction: Double? {
    guard let used, let total else { return nil }
    return used / total
  }

  static func gib(_ bytes: Double?) -> String {
    rate(bytes.map { $0 / 1_073_741_824 })
  }

  var label: String {
    "\(Self.gib(used)) / \(Self.gib(total)) GiB"
  }

  var detail: String {
    guard let used, let total else { return "服务器未返回完整的内存读数" }
    return "已用 \(Self.gib(used)) GiB · 可用 \(Self.gib(total - used)) GiB · 总计 \(Self.gib(total)) GiB"
  }
}

struct HostCPU {
  let model: String
  let detail: String
  let load: String

  init(_ data: JSON) {
    let spec = data["hardware_static"]
    let raw = spec["cpu_name"].text
    let name = raw.replacingOccurrences(
      of: #"(?i)\((R|TM)\)|\s+CPU\s+@.*$|\s+(\d+-Core )?Processor$"#,
      with: "", options: .regularExpression
    ).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    model = name.isEmpty ? "服务器 CPU" : name
    var parts = [raw.isEmpty ? model : raw]
    if spec["cores"].int > 0 { parts.append("\(spec["cores"].int) 核") }
    if spec["threads"].int > 0 { parts.append("\(spec["threads"].int) 线程") }
    detail = parts.joined(separator: " · ")
    if let percent = data["hardware"]["cpu"].number, (0...100).contains(percent) {
      load = "\(Int(percent.rounded()))%"
    } else {
      load = "–"
    }
  }
}
