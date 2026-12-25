import Foundation

/// 업데이트 노트 — 깃허브 릴리스 탭과 같은 내용이다. 안드로이드 `ReleaseNotesPane` 과 같은 구성.
///
/// 마크다운을 우리가 파싱하지 않는 이유:
///  - `AttributedString(markdown:)` 은 표·이미지·코드블록을 못 그린다.
///  - 직접 파서를 넣으면 GitHub 방언(alerts, 체크박스, 앵커)까지 따라가야 한다.
/// GitHub 가 `Accept: application/vnd.github.html+json` 이면 본문을 HTML 로 그려 `body_html` 로
/// 함께 주므로 그걸 쓴다.
enum ReleaseNotes {
    static let repo = "FlameLaunchers/FlameLauncher-iOS"

    struct Release: Decodable {
        let tagName: String
        let name: String?
        let publishedAt: String?
        let draft: Bool
        let prerelease: Bool
        let bodyHTML: String?

        enum CodingKeys: String, CodingKey {
            case name, draft, prerelease
            case tagName = "tag_name", publishedAt = "published_at", bodyHTML = "body_html"
        }
    }

    private static var endpoint: URL {
        URL(string: "https://api.github.com/repos/\(repo)/releases?per_page=10")!
    }

    /// 마지막으로 받아둔 HTML. 네트워크가 없을 때 이걸 보여준다.
    private static let cacheFile = Paths.caches.appending(path: "releases.html")

    /// - Returns: 릴리스들을 이어붙인 HTML 조각. 받지 못했고 받아둔 것도 없으면 nil.
    static func fetch() async -> String? {
        // ⚠️ 인증 없는 GitHub API 는 IP 당 시간당 60회다. 화면을 열 때마다 때리면 금방 막힌다 —
        //    받은 건 반드시 캐시하고, 실패하면 캐시로 돌아간다.
        let headers = [
            "Accept": "application/vnd.github.html+json",
            "User-Agent": "FlameLauncher-iOS",
        ]
        if let releases = try? await HTTP.json([Release].self, from: endpoint, headers: headers) {
            let html = fragment(for: releases)
            if !html.isEmpty {
                try? Data(html.utf8).write(to: cacheFile, options: .atomic)
                return html
            }
        }
        guard let cached = try? Data(contentsOf: cacheFile) else { return nil }
        return String(data: cached, encoding: .utf8)
    }

    /// "이름 · 태그 · 날짜 · 본문" 을 릴리스마다 이어붙인다.
    static func fragment(for releases: [Release]) -> String {
        releases.filter { !$0.draft }.map { release in
            let name = release.name.flatMap { $0.isEmpty ? nil : $0 } ?? release.tagName
            let date = release.publishedAt.map { " · \($0.prefix(10))" } ?? ""
            let pre = release.prerelease ? " · pre-release" : ""
            return """
            <article class="markdown-body"><h1>\(escaped(name))</h1>
            <p><code>\(escaped(release.tagName))</code>\(date)\(pre)</p>
            \(release.bodyHTML ?? "")</article>
            """
        }
        .joined(separator: "<hr>")
    }

    private static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    /// 앱 글꼴을 페이지 안에 통째로 넣는다. 웹 보기는 별도 프로세스라 앱에 등록한 글꼴을 못 쓰고,
    /// 커스텀 주소로 건네줘도 https 페이지에서는 거부당했다(실측).
    private static func fontFace(_ file: String, weight: Int) -> String {
        guard let url = Bundle.main.url(forResource: file, withExtension: "ttf"),
              let data = try? Data(contentsOf: url) else { return "" }
        return "@font-face { font-family: 'Galmuri'; font-weight: \(weight); "
            + "src: url('data:font/ttf;base64,\(data.base64EncodedString())'); }"
    }

    /// GitHub 다크 테마를 우리 팔레트로 옮긴 CSS 로 감싼다.
    ///
    /// ⚠️ 조각만 WKWebView 에 넣으면 기본 흰 배경에 세리프 폰트로 나온다 —
    ///    문서 껍데기와 스타일을 직접 씌워야 GitHub 처럼 보인다.
    static func page(wrapping fragment: String) -> String {
        """
        <!doctype html><html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        \(fontFace("Galmuri11", weight: 400))
        \(fontFace("Galmuri11-Bold", weight: 700))
        :root { color-scheme: dark; }
        body {
          margin: 0; padding: 20px 22px 40px;
          background: transparent; color: #FFFFFF;
          font: 12px/1.75 "Galmuri", -apple-system, sans-serif;
          -webkit-font-smoothing: none;
          -webkit-text-size-adjust: 100%;
        }
        .markdown-body { max-width: 900px; margin: 0 auto; }
        h1, h2, h3, h4 { color: #FFFFFF; font-weight: 700; line-height: 1.3; margin: 1.6em 0 .6em; }
        h1 { font-size: 24px; } h2 { font-size: 16px; color: #FFFF55; } h3, h4 { font-size: 12px; color: #55FFFF; }
        h1, h2, h3, h4 { text-shadow: 1px 1px 0 #3F3F3F; }
        h1, h2 { border-bottom: 1px solid #5C5C5C; padding-bottom: .3em; }
        a { color: #8FB4FF; text-decoration: none; }
        a:hover { text-decoration: underline; }
        p, li { color: #D6D6D6; }
        strong { color: #FFFFFF; }
        code {
          background: #000; color: #FFFFA0; padding: .16em .4em;
          font-family: "Galmuri", ui-monospace, monospace; font-size: 12px;
        }
        pre {
          background: rgba(0,0,0,.6); border: 2px solid #5C5C5C;
          padding: 13px 15px; overflow-x: auto;
        }
        pre code { background: none; color: #D6D6D6; padding: 0; }
        blockquote {
          margin: 1em 0; padding: .2em 0 .2em 14px;
          border-left: 4px solid #458E2C; color: #B4B4B4;
        }
        table { border-collapse: collapse; width: 100%; margin: 1em 0; display: block; overflow-x: auto; }
        th, td { border: 1px solid #5C5C5C; padding: 7px 11px; text-align: left; }
        th { background: #000; color: #FFFFFF; }
        img { max-width: 100%; height: auto; }
        hr { border: 0; border-top: 1px solid #5C5C5C; margin: 1.8em 0; }
        ul, ol { padding-left: 1.35em; }
        /* GitHub 의 앵커 링크(제목 옆 🔗)는 터치 환경에서 쓸모가 없다 */
        .anchor, .octicon-link { display: none !important; }
        </style></head><body>\(fragment)</body></html>
        """
    }
}
