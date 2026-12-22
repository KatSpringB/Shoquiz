//
//  WBQuestion.swift
//  WBQuestion
//
//  Created by kat on 9/29/26.
//

import SwiftUI
import Combine
import WebKit
import UniformTypeIdentifiers

// MARK: - Model

struct WBQuestion {
    var prompt: String
    var type: String            // typed / 2choice / explain / blank / html
    var answers: [String]       // accepted correct answers (first is shown)
    var wrong: [String]         // wrong choices (for choice questions)
    var start: String           // blank: text before the gap
    var end: String             // blank: text after the gap
    var explanation: String
    var html: String
}

// MARK: - Parser

enum WBParser {
    static func parse(data: Data, fileName: String) -> (title: String, questions: [WBQuestion])? {
        let base = (fileName as NSString).deletingPathExtension
        if let obj = try? JSONSerialization.jsonObject(with: data) {
            return parseJSON(obj, fallbackTitle: base)
        }
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else { return nil }
        return parseText(text, fallbackTitle: base)
    }

    // Values in .shoquizn are arrays: "type": ["typed"], "answers": ["x"], etc.
    private static func strs(_ v: Any?) -> [String] {
        if let a = v as? [Any] { return a.map { "\($0)" }.filter { !$0.isEmpty } }
        if let s = v as? String, !s.isEmpty { return [s] }
        return []
    }

    static func parseJSON(_ obj: Any, fallbackTitle: String) -> (String, [WBQuestion])? {
        guard let d = obj as? [String: Any], let qd = d["questions"] as? [String: Any] else { return nil }
        let title = strs(d["title"]).first ?? fallbackTitle
        var out: [WBQuestion] = []

        for (key, val) in qd {
            guard let v = val as? [String: Any] else { continue }
            let type = strs(v["type"]).first ?? "typed"
            let prompt = strs(v["prompts"]).first ?? key

            var answers: [String] = []
            for k in ["answers", "checkanswers", "blank", "correct", "answer"] {
                answers = strs(v[k])
                if !answers.isEmpty { break }
            }
            let wrong = strs(v["wronganswers"])
                .flatMap { $0.components(separatedBy: ",") }
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }

            var start = strs(v["start"]).first ?? ""
            var end = strs(v["end"]).first ?? ""
            if type == "blank" && start.isEmpty && end.isEmpty,
               let r = prompt.range(of: "_{2,}", options: .regularExpression) {
                start = String(prompt[prompt.startIndex..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
                end = String(prompt[r.upperBound...]).trimmingCharacters(in: .whitespaces)
            }
            out.append(WBQuestion(prompt: prompt, type: type, answers: answers, wrong: wrong,
                                  start: start, end: end,
                                  explanation: strs(v["explanation"]).first ?? "",
                                  html: strs(v["html"]).first ?? ""))
        }
        out.sort { $0.prompt < $1.prompt }   // JSON dictionaries have no order
        return out.isEmpty ? nil : (title, out)
    }

    // Blooket / Kahoot CSV, TSV, "prompt, answer" rows, or Q:/A: text
    static func parseText(_ text: String, fallbackTitle: String) -> (String, [WBQuestion])? {
        let delim: Character = text.contains("\t") ? "\t" : ","
        let rows = csvRows(text, delim: delim).filter { !$0.allSatisfy { $0.isEmpty } }
        guard !rows.isEmpty else { return nil }
        var out: [WBQuestion] = []
        let header = rows[0].map { $0.lowercased() }

        func blank(_ p: String, _ a: [String]) -> WBQuestion {
            WBQuestion(prompt: p, type: "typed", answers: a, wrong: [], start: "", end: "", explanation: "", html: "")
        }

        if let qi = header.firstIndex(where: { $0.contains("question") }) {
            let ansIdx = header.indices.filter { header[$0].hasPrefix("answer") }
            let ci = header.firstIndex { $0.contains("correct") }
            for r in rows.dropFirst() where r.count > qi && !r[qi].isEmpty {
                let opts = ansIdx.compactMap { $0 < r.count ? r[$0] : nil }.filter { !$0.isEmpty }
                var q = blank(r[qi], [])
                if opts.count > 1 {
                    var picks: [Int] = []
                    if let ci = ci, ci < r.count {
                        picks = r[ci].split(whereSeparator: { ",; ".contains($0) }).compactMap { Int($0) }
                    }
                    let good = picks.compactMap { $0 >= 1 && $0 <= opts.count ? opts[$0 - 1] : nil }
                    q.type = "2choice"
                    q.answers = good.isEmpty ? [opts[0]] : good
                    q.wrong = opts.filter { !q.answers.contains($0) }
                } else if let f = opts.first { q.answers = [f] }
                out.append(q)
            }
        } else {
            for r in rows where r.count >= 2 {
                var q = blank(r[0], [r[1]])
                if r.count > 2 { q.explanation = r[2] }
                out.append(q)
            }
            if out.isEmpty {
                var cur: String?
                for line in text.components(separatedBy: .newlines) {
                    let t = line.trimmingCharacters(in: .whitespaces)
                    if t.lowercased().hasPrefix("q:") { cur = String(t.dropFirst(2)).trimmingCharacters(in: .whitespaces) }
                    else if t.lowercased().hasPrefix("a:"), let c = cur {
                        out.append(blank(c, [String(t.dropFirst(2)).trimmingCharacters(in: .whitespaces)]))
                        cur = nil
                    }
                }
            }
        }
        return out.isEmpty ? nil : (fallbackTitle, out)
    }

    static func csvRows(_ s: String, delim: Character) -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field = "", inQ = false
        let chars = Array(s)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if inQ {
                if c == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" { field.append("\""); i += 1 } else { inQ = false }
                } else { field.append(c) }
            } else if c == "\"" { inQ = true }
            else if c == delim { row.append(field); field = "" }
            else if c == "\n" || c == "\r" {
                if c == "\r" && i + 1 < chars.count && chars[i + 1] == "\n" { i += 1 }
                row.append(field); field = ""; rows.append(row); row = []
            } else { field.append(c) }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows.map { $0.map { $0.trimmingCharacters(in: .whitespaces) } }
    }
}

// MARK: - Options

final class WBOptions: ObservableObject {
    @Published var pageTitle = ""
    @Published var emoji = ""
    @Published var theme = "Midnight"
    @Published var accent = Color.blue
    @Published var background = Color(red: 0.07, green: 0.08, blue: 0.12)
    @Published var textColor = Color.white
    @Published var font = "System"
    @Published var cornerRadius: Double = 16
    @Published var gradient = true
    @Published var shuffleQuestions = true
    @Published var showExplanations = true
    @Published var showProgress = true
    @Published var timerSeconds = 0
    @Published var teacherMode = false
    @Published var caseSensitive = false
    @Published var footer = "Made with Shoquiz"

    static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r / 255, green: g / 255, blue: b / 255) }

    static let themeNames = ["Midnight", "Light", "Forest", "Sunset", "Ocean",
                             "Rose", "Lavender", "Mint", "Coffee", "Neon", "Slate",
                             "Candy", "Sand", "Dracula", "Cherry", "Paper"]

    static let themes: [String: (bg: Color, text: Color, accent: Color)] = [
        "Midnight": (rgb(18, 20, 31), .white, .blue),
        "Light":    (rgb(247, 247, 250), rgb(26, 26, 31), .purple),
        "Forest":   (rgb(15, 36, 26), rgb(230, 255, 235), .green),
        "Sunset":   (rgb(41, 18, 26), rgb(255, 237, 230), .orange),
        "Ocean":    (rgb(10, 31, 51), rgb(230, 247, 255), .teal),
        "Rose":     (rgb(255, 240, 245), rgb(74, 26, 46), rgb(233, 64, 120)),
        "Lavender": (rgb(243, 238, 255), rgb(40, 28, 74), rgb(124, 92, 230)),
        "Mint":     (rgb(233, 250, 243), rgb(16, 58, 44), rgb(20, 184, 133)),
        "Coffee":   (rgb(43, 30, 22), rgb(245, 232, 220), rgb(201, 138, 76)),
        "Neon":     (rgb(8, 8, 16), rgb(230, 255, 250), rgb(0, 255, 200)),
        "Slate":    (rgb(30, 41, 59), rgb(226, 232, 240), rgb(56, 189, 248)),
        "Candy":    (rgb(255, 245, 252), rgb(70, 30, 70), rgb(255, 105, 180)),
        "Sand":     (rgb(250, 243, 228), rgb(68, 52, 34), rgb(214, 140, 45)),
        "Dracula":  (rgb(40, 42, 54), rgb(248, 248, 242), rgb(189, 147, 249)),
        "Cherry":   (rgb(30, 8, 12), rgb(255, 232, 235), rgb(225, 29, 72)),
        "Paper":    (rgb(255, 255, 255), rgb(17, 17, 17), rgb(17, 17, 17))
    ]

    static let fonts: [(name: String, css: String)] = [
        ("System", "-apple-system, Helvetica, Arial, sans-serif"),
        ("Serif", "Georgia, 'Times New Roman', serif"),
        ("Rounded", "ui-rounded, 'SF Pro Rounded', Helvetica, sans-serif"),
        ("Mono", "ui-monospace, Menlo, monospace")
    ]

    func applyTheme(_ name: String) {
        theme = name
        guard let t = WBOptions.themes[name] else { return }
        background = t.bg; textColor = t.text; accent = t.accent
    }
}

func wbHex(_ c: Color) -> String {
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
    return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
}

// MARK: - HTML generator

enum WBHTMLGenerator {
    static func generate(title: String, questions: [WBQuestion], o: WBOptions) -> String {
        let qs: [[String: Any]] = questions.map {
            ["prompt": $0.prompt, "type": $0.type, "answers": $0.answers, "wrong": $0.wrong,
             "start": $0.start, "end": $0.end, "explanation": $0.explanation, "html": $0.html]
        }
        let cfg: [String: Any] = [
            "shuffleQ": o.shuffleQuestions, "expl": o.showExplanations, "progress": o.showProgress,
            "timer": o.timerSeconds, "teacher": o.teacherMode, "cs": o.caseSensitive
        ]
        func json(_ v: Any) -> String {
            let d = (try? JSONSerialization.data(withJSONObject: v)) ?? Data("[]".utf8)
            return (String(data: d, encoding: .utf8) ?? "[]")
                .replacingOccurrences(of: "</", with: "<\\/")
                .replacingOccurrences(of: "\u{2028}", with: "\\u2028")
                .replacingOccurrences(of: "\u{2029}", with: "\\u2029")
        }
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        }
        let shown = o.pageTitle.isEmpty ? title : o.pageTitle
        let css = WBOptions.fonts.first { $0.name == o.font }?.css ?? WBOptions.fonts[0].css
        let bgCSS = o.gradient
            ? "linear-gradient(160deg,var(--bg),color-mix(in srgb,var(--ac) 32%,var(--bg))) fixed"
            : "var(--bg)"
        return template
            .replacingOccurrences(of: "__TITLE__", with: esc(shown))
            .replacingOccurrences(of: "__EMOJI__", with: esc(o.emoji))
            .replacingOccurrences(of: "__BG__", with: wbHex(o.background))
            .replacingOccurrences(of: "__BGCSS__", with: bgCSS)
            .replacingOccurrences(of: "__FG__", with: wbHex(o.textColor))
            .replacingOccurrences(of: "__ACCENT__", with: wbHex(o.accent))
            .replacingOccurrences(of: "__FONT__", with: css)
            .replacingOccurrences(of: "__RADIUS__", with: "\(Int(o.cornerRadius))")
            .replacingOccurrences(of: "__FOOTER__", with: esc(o.footer))
            .replacingOccurrences(of: "__CFG__", with: json(cfg))
            .replacingOccurrences(of: "__DATA__", with: json(qs))
    }

    static let template = #"""
<!DOCTYPE html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>__TITLE__</title>
<style>
:root{--bg:__BG__;--fg:__FG__;--ac:__ACCENT__;--r:__RADIUS__px}
*{box-sizing:border-box}
body{margin:0;background:__BGCSS__;color:var(--fg);font-family:__FONT__;min-height:100vh;display:flex;justify-content:center}
#app{width:100%;max-width:680px;padding:24px 18px 60px}
h1{font-size:1.5rem;margin:8px 0 16px}
.card{background:color-mix(in srgb,var(--fg) 8%,transparent);border-radius:var(--r);padding:20px;margin-bottom:14px}
.prompt{font-size:1.2rem;font-weight:600;line-height:1.6}
.bar{height:6px;border-radius:3px;background:color-mix(in srgb,var(--fg) 15%,transparent);overflow:hidden;margin-bottom:14px}
.bar>div{height:100%;background:var(--ac);transition:width .3s}
button,input,textarea{font:inherit;color:inherit}
.opt,.btn{display:block;width:100%;text-align:left;padding:14px 16px;margin-top:10px;border-radius:var(--r);border:2px solid color-mix(in srgb,var(--fg) 20%,transparent);background:transparent;cursor:pointer}
.opt:hover{border-color:var(--ac)}
.btn{background:var(--ac);border-color:var(--ac);color:#fff;text-align:center;font-weight:600}
.btn.ghost{background:transparent;color:var(--fg)}
input[type=text],textarea{width:100%;margin-top:12px;padding:12px;border-radius:var(--r);border:2px solid color-mix(in srgb,var(--fg) 20%,transparent);background:transparent}
input.gap{display:inline-block;width:9em;margin:0 6px;padding:4px 8px;text-align:center}
.good{border-color:#2ecc71!important;background:rgba(46,204,113,.18)}
.bad{border-color:#e74c3c!important;background:rgba(231,76,60,.18)}
.meta{display:flex;justify-content:space-between;opacity:.7;font-size:.9rem;margin-bottom:8px}
.note{margin-top:12px;padding:12px;border-radius:var(--r);background:color-mix(in srgb,var(--ac) 18%,transparent)}
iframe{width:100%;height:260px;border:0;border-radius:var(--r);background:#fff;margin-top:12px}
footer{text-align:center;opacity:.5;font-size:.8rem;margin-top:30px}
.big{font-size:3rem;font-weight:700;text-align:center;margin:10px 0}
</style></head><body><div id="app"></div>
<script>
const CFG=__CFG__;let Q=__DATA__;const TITLE=document.title,EMO="__EMOJI__";
function shuffle(a){a=a.slice();for(let i=a.length-1;i>0;i--){const j=Math.floor(Math.random()*(i+1));[a[i],a[j]]=[a[j],a[i]]}return a}
function esc(s){return String(s).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]))}
function norm(s){s=String(s).trim();return CFG.cs?s:s.toLowerCase()}
const app=document.getElementById('app');
let i=0,score=0,tm=null,left=0,answered=false;
function head(){return '<h1>'+(EMO?EMO+' ':'')+esc(TITLE)+'</h1>'}
function start(){Q=CFG.shuffleQ?shuffle(Q):Q.slice();i=0;score=0;show()}
function isChoice(q){return q.wrong.length>0}
function correct(q){return q.answers.map(norm)}
function show(){
  clearInterval(tm);answered=false;
  if(i>=Q.length)return done();
  const q=Q[i];
  let h=head();
  if(CFG.progress)h+='<div class="bar"><div style="width:'+(i/Q.length*100)+'%"></div></div>';
  h+='<div class="meta"><span>Question '+(i+1)+' of '+Q.length+'</span><span id="t"></span></div><div class="card">';
  if(q.type==='blank'&&(q.start||q.end)){
    h+='<div class="prompt">'+esc(q.start)+' <input type="text" class="gap" id="in" autocomplete="off"> '+esc(q.end)+'</div>';
  }else{
    h+='<div class="prompt">'+esc(q.prompt)+'</div>';
  }
  if(q.type==='html'&&q.html)h+='<iframe sandbox="" srcdoc="'+esc(q.html)+'"></iframe>';
  if(CFG.teacher)h+='<div class="note"><b>Answer:</b> '+esc(q.answers.join(' / '))+'</div>';
  if(isChoice(q)){
    shuffle([q.answers[0]].concat(q.wrong)).forEach(x=>h+='<button class="opt">'+esc(x)+'</button>');
  }else if(q.type==='explain'||q.type==='html'){
    h+='<textarea id="in" rows="3" placeholder="Your answer..."></textarea><button class="btn" id="rev">Reveal answer</button>';
  }else if(q.type==='blank'&&(q.start||q.end)){
    h+='<button class="btn" id="go">Check</button>';
  }else{
    h+='<input type="text" id="in" placeholder="Type your answer" autocomplete="off"><button class="btn" id="go">Check</button>';
  }
  h+='<div id="fb"></div></div>';
  app.innerHTML=h+'<footer>__FOOTER__</footer>';
  app.querySelectorAll('.opt').forEach(b=>b.onclick=()=>pick(b,q));
  const go=document.getElementById('go'),inp=document.getElementById('in');
  if(go)go.onclick=()=>check(q);
  if(inp&&go)inp.onkeydown=e=>{if(e.key==='Enter')check(q)};
  const rev=document.getElementById('rev');if(rev)rev.onclick=()=>reveal(q);
  if(CFG.timer>0){left=CFG.timer;tick();tm=setInterval(tick,1000)}
}
function tick(){const t=document.getElementById('t');if(t)t.textContent='⏱ '+left+'s';if(left--<=0){clearInterval(tm);if(!answered)finish(false,Q[i],true)}}
function pick(b,q){
  if(answered)return;
  const ok=correct(q).includes(norm(b.textContent));
  app.querySelectorAll('.opt').forEach(x=>{if(correct(q).includes(norm(x.textContent)))x.classList.add('good')});
  if(!ok)b.classList.add('bad');
  finish(ok,q);
}
function check(q){if(answered)return;finish(correct(q).includes(norm(document.getElementById('in').value)),q)}
function reveal(q){
  if(answered)return;answered=true;clearInterval(tm);
  document.getElementById('fb').innerHTML='<div class="note"><b>Answer:</b> '+esc(q.answers.join(' / '))+(CFG.expl&&q.explanation?'<br><br>'+esc(q.explanation):'')+'</div><button class="btn" id="y">I got it</button><button class="btn ghost" id="n">Missed it</button>';
  document.getElementById('y').onclick=()=>{score++;i++;show()};
  document.getElementById('n').onclick=()=>{i++;show()};
}
function finish(ok,q,timeout){
  if(answered)return;answered=true;clearInterval(tm);if(ok)score++;
  app.querySelectorAll('.opt,#go,#in').forEach(x=>x.disabled=true);
  let m=ok?'✅ Correct!':(timeout?'⏰ Time is up.':'❌ Not quite.');
  if(!ok&&!isChoice(q))m+=' Answer: <b>'+esc(q.answers.join(' / '))+'</b>';
  if(CFG.expl&&q.explanation)m+='<br><br>'+esc(q.explanation);
  document.getElementById('fb').innerHTML='<div class="note">'+m+'</div><button class="btn" id="nx">'+(i+1>=Q.length?'Finish':'Next')+'</button>';
  document.getElementById('nx').onclick=()=>{i++;show()};
}
function done(){
  const p=Math.round(score/Q.length*100);
  app.innerHTML=head()+'<div class="card"><div class="big">'+p+'%</div><p style="text-align:center">'+score+' of '+Q.length+' correct</p><button class="btn" id="re">Play again</button></div><footer>__FOOTER__</footer>';
  document.getElementById('re').onclick=start;
}
start();
</script></body></html>
"""#
}

// MARK: - Helpers

struct WBWebPreview: UIViewRepresentable {
    let html: String
    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var last = "" }
    func makeUIView(context: Context) -> WKWebView {
        let v = WKWebView(frame: .zero)
        v.isOpaque = false
        return v
    }
    func updateUIView(_ v: WKWebView, context: Context) {
        if context.coordinator.last != html {
            context.coordinator.last = html
            v.loadHTMLString(html, baseURL: nil)
        }
    }
}

struct WBShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

struct WBFilePicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(onPick) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let p = UIDocumentPickerViewController(forOpeningContentTypes: [.data, .json, .plainText, .commaSeparatedText, .text], asCopy: true)
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        init(_ f: @escaping (URL) -> Void) { onPick = f }
        func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let u = urls.first { onPick(u) }
        }
    }
}

struct WBChip: View {
    let label: String
    var icon: String? = nil
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon = icon { Image(systemName: icon) }
                Text(label).lineLimit(1)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 14).padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(Capsule().fill(selected ? Color.accentColor : Color(UIColor.secondarySystemBackground)))
            .foregroundColor(selected ? .white : .primary)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct WBShareButton: View {
    let label: String
    let icon: String
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                Text(label).lineLimit(1)
            }
            .font(.footnote.weight(.semibold))
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
        }
        .modifier(WBShareButtonStyle(prominent: prominent))
    }
}

private struct WBShareButtonStyle: ViewModifier {
    let prominent: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            if prominent {
                content
                    .buttonStyle(.glass)
            } else {
                content
                    .buttonStyle(.plain)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(UIColor.secondarySystemBackground))
                    )
            }
        } else {
            content
                .buttonStyle(.plain)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(prominent ? Color.accentColor : Color(UIColor.secondarySystemBackground))
                )
                .foregroundColor(prominent ? .white : .primary)
        }
    }
}

// MARK: - Main view

struct WebBuilderView: View {
    @StateObject private var opts = WBOptions()
    @State private var title = ""
    @State private var questions: [WBQuestion] = []
    @State private var localFiles: [URL] = []
    @State private var tab = 0
    @State private var showPicker = false
    @State private var shareItems: [Any] = []
    @State private var showShare = false
    @State private var toast: String?
    @State private var error: String?

    private var html: String { WBHTMLGenerator.generate(title: title, questions: questions, o: opts) }
    private let grid = [GridItem(.adaptive(minimum: 130), spacing: 10)]
    private let swatches: [Color] = [.blue, .purple, .pink, .red, .orange, .yellow, .green, .teal]

    var body: some View {
        VStack(spacing: 0) {
            previewArea
            Picker("", selection: $tab) {
                Text("Theme").tag(0)
                Text("Style").tag(1)
                Text("Play").tag(2)
                Text("Text").tag(3)
            }
            .pickerStyle(SegmentedPickerStyle())
            .padding(.horizontal).padding(.vertical, 10)
            ScrollView { panel.padding(.horizontal).padding(.bottom, 24) }
        }
        .navigationBarTitle("ChromeBook Export", displayMode: .inline)
        .navigationBarItems(trailing:
            Menu {
                Button(action: shareHTMLFile) { Label("Share as .html file", systemImage: "doc.richtext") }
            //    Button(action: shareB64Link) { Label("Share as base64 link", systemImage: "link") }
              //  Button(action: copyB64Link) { Label("Copy base64 link", systemImage: "doc.on.doc") }
            } label: {
                Image(systemName: "square.and.arrow.up")
            }
            .disabled(questions.isEmpty)
        )
        .onAppear(perform: refreshLocal)
        .sheet(isPresented: $showPicker) { WBFilePicker { url in load(url) } }
        .sheet(isPresented: $showShare) { WBShareSheet(items: shareItems) }
        .overlay(toastView, alignment: .top)
    }

    // MARK: Preview

    private var previewArea: some View {
        VStack(spacing: 8) {
            ZStack {
                if questions.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "play.laptopcomputer").font(.system(size: 44)).foregroundColor(.accentColor)
                        Text("Email a Shoquiz to play on Chromebooks").font(.headline)
                        Text("Import a .shoquizn, Blooket/Kahoot CSV, or text file").font(.footnote).foregroundColor(.secondary)
                        Button("Import file") { showPicker = true }
                            .padding(.horizontal, 22).padding(.vertical, 10)
                            .background(Capsule().fill(Color.accentColor)).foregroundColor(.white)
                        if !localFiles.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack {
                                    ForEach(localFiles, id: \.self) { f in
                                        Button(f.deletingPathExtension().lastPathComponent) { load(f) }
                                            .font(.footnote)
                                            .padding(.horizontal, 12).padding(.vertical, 7)
                                            .background(Capsule().fill(Color(UIColor.secondarySystemBackground)))
                                    }
                                }.padding(.horizontal)
                            }
                        }
                        if let e = error { Text(e).font(.footnote).foregroundColor(.red) }
                    }
                } else {
                    WBWebPreview(html: html)
                }
            }
            .frame(height: 360)
            .background(Color(UIColor.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.gray.opacity(0.3), lineWidth: 1))
            .padding(.horizontal)

            if !questions.isEmpty {
                HStack {
                    Text("\(title) · \(questions.count) questions").font(.footnote).foregroundColor(.secondary).lineLimit(1)
                    Spacer()
                    Button("Load another") { showPicker = true }.font(.footnote)
                }.padding(.horizontal, 20)

                HStack(spacing: 8) {
                    WBShareButton(label: "Share as .html", icon: "square.and.arrow.up", prominent: true, action: shareHTMLFile)
               //     WBShareButton(label: "Link", icon: "link", action: shareB64Link)
                 //   WBShareButton(label: "Copy link", icon: "doc.on.doc", action: copyB64Link)
                }.padding(.horizontal)
            }
        }
        .padding(.top, 8)
    }

    // MARK: Panels

    @ViewBuilder private var panel: some View {
        if tab == 0 { themePanel }
        else if tab == 1 { stylePanel }
        else if tab == 2 { playPanel }
        else { textPanel }
    }

    private var themePanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Presets").font(.footnote).foregroundColor(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(WBOptions.themeNames, id: \.self) { n in
                        let t = WBOptions.themes[n]!
                        Button { opts.applyTheme(n) } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                                                    if #available(iOS 26.0, *) {

                                                                    RoundedRectangle(cornerRadius: 18).fill(t.bg)
                                                                    VStack(spacing: 6) {
                                                                        Text("Aa").font(.headline).foregroundColor(t.text)
                                                                        Capsule().fill(t.accent).frame(width: 34, height: 8)
                                                                    }
                                } else {

                                                                    RoundedRectangle(cornerRadius: 14).fill(t.bg)
                                                                    VStack(spacing: 6) {
                                                                        Text("Aa").font(.headline).foregroundColor(t.text)
                                                                        Capsule().fill(t.accent).frame(width: 34, height: 8)
                                                                    }
                                }
                                                                }

                                .frame(width: 84, height: 84)
                                .background {
                                    if #available(iOS 26.0, *) {
                                        RoundedRectangle(cornerRadius: 18)
                                            .glassEffect(
                                                .regular.tint(
                                                    opts.theme == n
                                                        ? Color.accentColor
                                                        : Color.gray.opacity(0.3)
                                                ),
                                                in: RoundedRectangle(cornerRadius: 18)
                                            )
                                            .padding(-0.60)
                                    } else {
                                        RoundedRectangle(cornerRadius: 14)
                                            .stroke(
                                                opts.theme == n
                                                    ? Color.accentColor
                                                    : Color.gray.opacity(0.3),
                                                lineWidth: opts.theme == n ? 3 : 1
                                            )
                                    }
                                }
                                Text(n).font(.caption).foregroundColor(.primary)
                            }
                        }.buttonStyle(PlainButtonStyle())
                    }
                }.padding(.vertical, 2)
            }
            Text("Accent").font(.footnote).foregroundColor(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(0..<swatches.count, id: \.self) { k in
                        Button { opts.accent = swatches[k] } label: {
                            Circle().fill(swatches[k]).frame(width: 34, height: 34)
                                .overlay(Circle().stroke(Color.primary, lineWidth: wbHex(opts.accent) == wbHex(swatches[k]) ? 3 : 0))
                        }.buttonStyle(PlainButtonStyle())
                    }
                    ColorPicker("", selection: $opts.accent).labelsHidden()
                }
            }
            HStack(spacing: 24) {
                VStack { ColorPicker("", selection: $opts.background).labelsHidden(); Text("Background").font(.caption) }
                VStack { ColorPicker("", selection: $opts.textColor).labelsHidden(); Text("Text").font(.caption) }
            }
        }
    }

    private var stylePanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Font").font(.footnote).foregroundColor(.secondary)
            LazyVGrid(columns: grid, spacing: 10) {
                ForEach(WBOptions.fonts, id: \.name) { f in
                    Button { opts.font = f.name } label: {
                        Text("Aa \(f.name)")
                            .font(f.name == "Serif" ? .system(.body, design: .serif) : f.name == "Mono" ? .system(.body, design: .monospaced) : f.name == "Rounded" ? .system(.body, design: .rounded) : .body)
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color(UIColor.secondarySystemBackground)))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.accentColor, lineWidth: opts.font == f.name ? 3 : 0))
                            .foregroundColor(.primary)
                    }.buttonStyle(PlainButtonStyle())
                }
            }
            Text("Corners").font(.footnote).foregroundColor(.secondary)
            HStack(spacing: 12) {
                ForEach([0.0, 8.0, 16.0, 24.0, 30.0], id: \.self) { r in
                    Button { opts.cornerRadius = r } label: {
                        RoundedRectangle(cornerRadius: r / 2.5)
                            .stroke(Color.primary, lineWidth: 2)
                            .frame(width: 46, height: 46)
                            .background(RoundedRectangle(cornerRadius: r / 2.5).fill(opts.cornerRadius == r ? Color.accentColor.opacity(0.35) : Color.clear))
                    }.buttonStyle(PlainButtonStyle())
                }
            }
            Text("Background").font(.footnote).foregroundColor(.secondary)
            HStack(spacing: 10) {
                WBChip(label: "Solid", icon: "square.fill", selected: !opts.gradient) { opts.gradient = false }
                WBChip(label: "Gradient", icon: "circle.lefthalf.filled", selected: opts.gradient) { opts.gradient = true }
            }
        }
    }

    private var playPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: grid, spacing: 10) {
                WBChip(label: "Shuffle", icon: "shuffle", selected: opts.shuffleQuestions) { opts.shuffleQuestions.toggle() }
                WBChip(label: "Explanations", icon: "text.bubble", selected: opts.showExplanations) { opts.showExplanations.toggle() }
                WBChip(label: "Progress bar", icon: "chart.bar", selected: opts.showProgress) { opts.showProgress.toggle() }
                WBChip(label: "Show answers", icon: "eye", selected: opts.teacherMode) { opts.teacherMode.toggle() }
                WBChip(label: "Case sensitive", icon: "textformat", selected: opts.caseSensitive) { opts.caseSensitive.toggle() }
            }
            Text("Timer per question").font(.footnote).foregroundColor(.secondary)
            HStack(spacing: 8) {
                ForEach([0, 10, 20, 30, 60], id: \.self) { s in
                    WBChip(label: s == 0 ? "Off" : "\(s)s", selected: opts.timerSeconds == s) { opts.timerSeconds = s }
                }
            }
        }
    }

    private var textPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Page title (defaults to quiz title)", text: $opts.pageTitle).textFieldStyle(RoundedBorderTextFieldStyle())
            TextField("Header emoji", text: $opts.emoji).textFieldStyle(RoundedBorderTextFieldStyle())
            TextField("Footer text", text: $opts.footer).textFieldStyle(RoundedBorderTextFieldStyle())
        }
    }

    // MARK: Actions

    private func refreshLocal() {
        let dir = ShoquizViewModel.docs
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        localFiles = files.filter { $0.pathExtension.lowercased() == "shoquizn" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func load(_ url: URL) {
        error = nil
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url),
              let r = WBParser.parse(data: data, fileName: url.lastPathComponent) else {
            error = "Couldn't read that file."
            return
        }
        title = r.title
        questions = r.questions
    }

    // MARK: Sharing

    private var safeName: String {
        (title.isEmpty ? "quiz" : title).replacingOccurrences(of: "/", with: "-")
    }

    private var b64Link: String {
        "data:text/html;charset=utf-8;base64," + Data(html.utf8).base64EncodedString()
    }

    private func shareHTMLFile() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(safeName + ".html")
        do {
            try html.write(to: url, atomically: true, encoding: .utf8)
            shareItems = [url]
            showShare = true
        } catch { showToast("Export failed") }
    }

    private func shareB64Link() {
        shareItems = [b64Link]
        showShare = true
    }

    private func copyB64Link() {
        let link = b64Link
        UIPasteboard.general.string = link
        showToast("Link copied (\(link.count / 1024) KB)")
    }

    private func showToast(_ msg: String) {
        toast = msg
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { toast = nil }
    }

    @ViewBuilder private var toastView: some View {
        if let t = toast {
            Text(t)
                .font(.footnote.weight(.medium))
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Capsule().fill(Color(UIColor.secondarySystemBackground)))
                .overlay(Capsule().stroke(Color.gray.opacity(0.3), lineWidth: 1))
                .padding(.top, 8)
                .transition(.opacity)
        }
    }
}
