import SwiftUI

/// 12×12 픽셀 아이콘. **전부 직접 그린 그림이다** — 마인크래프트 텍스처는 저작권이 있어 넣지 않는다.
///
/// 한 글자가 한 픽셀이고 색은 `palette` 가 정한다(`.` 은 투명).
/// SF Symbols·이모지 대신 쓴다: 둘 다 매끈한 곡선이라 픽셀 화면에서 혼자 튄다.
enum PixelIcon: String, CaseIterable {
    case block, chest, sliders, keyboard, book
    case disk, star, grid
    case jump, diagonal, sneak, sprint, sword, menu, chat, camera, drop, gamepad
    case search, check, cross, warning, trash, download, play, key, clock, globe, memory
    case recycle, mouse, rocket, cloud, monitor, resize, ice, joystick, lava, puzzle, painting
    case potion, map, back, forward, person, gear, signal, copy, info, sleep, bolt, sound
    case more, plus, minus

    /// 이 그림을 `size` 근처에서 **픽셀이 뭉개지지 않는** 크기로 그린다.
    func view(_ size: CGFloat) -> some View {
        let scale = UIScreen.main.scale
        let side = max(1, (size * scale / 12).rounded()) * 12 / scale
        return Image(uiImage: image).interpolation(.none).resizable()
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }

    private static var cache: [PixelIcon: UIImage] = [:]

    var image: UIImage {
        if let hit = Self.cache[self] { return hit }
        let made = Self.render(rows)
        Self.cache[self] = made
        return made
    }

    private static func render(_ rows: [String]) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12), format: format).image { context in
            for (y, row) in rows.enumerated() {
                for (x, character) in row.enumerated() {
                    guard let rgb = palette[character] else { continue }
                    UIColor(FlameColor.hex(rgb)).setFill()
                    context.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
    }

    private static let palette: [Character: UInt32] = [
        "K": 0x141414, "k": 0x333333, "D": 0x6B6B6B, "G": 0xA6A6A6, "L": 0xD6D6D6, "W": 0xFFFFFF,
        "R": 0xE0483E, "r": 0x8C231C, "O": 0xF08A2C, "Y": 0xFBDD4C, "y": 0xBF8F1D,
        "N": 0x8C5E34, "n": 0x55371C, "T": 0xC99C62,
        "E": 0x63B83F, "e": 0x3B7D27, "B": 0x4A7BE0, "b": 0x284A96, "C": 0x7DE8E4, "c": 0x2F9E9B,
        "P": 0xB06BE0, "p": 0x6E3A9C,
    ]

    /// 줄마다 12글자, 12줄. (`testPixelIconsAreTwelveByTwelve` 가 확인한다)
    var rows: [String] { Self.art[self]! }

    private static let art: [PixelIcon: [String]] = [
        .block: ["............", ".eEEEeEEEEe.", ".EEeEEEEeEE.", ".EeENEeENeE.", ".NENNNENNNN.", ".NNNnNNNNTN.",
                 ".NTNNNNnNNN.", ".NNNNTNNNNN.", ".NnNNNNNNnN.", ".NNNNNnNNNN.", ".nnnnnnnnnn.", "............"],
        .chest: ["............", ".nnnnnnnnnn.", "nTTTTTTTTTTn", "nNNNNNNNNNNn", "nNNNNNNNNNNn", "nnnnnLLnnnnn",
                 "nNNNNLLNNNNn", "nNNNNGGNNNNn", "nNNNNNNNNNNn", "nNNNNNNNNNNn", "nnnnnnnnnnnn", "............"],
        .sliders: ["...LL.......", "GGGLLGGGGGGG", "...DD.......", "............", ".......LL...", "GGGGGGGLLGGG",
                   ".......DD...", "............", "..LL........", "GGLLGGGGGGGG", "..DD........", "............"],
        .keyboard: ["............", "............", "LLLLLLLLLLLL", "LkLkLkLkLkLL", "LLLLLLLLLLLL", "LLkLkLkLkLkL",
                    "LLLLLLLLLLLL", "LkLkkkkkkLkL", "LLLLLLLLLLLL", "DDDDDDDDDDDD", "............", "............"],
        .book: ["............", "..rrrrrrrrr.", ".rRRRRRRRRr.", ".rRYYYYYRRr.", ".rRRRRRRRRr.", ".rRRYYYRRRr.",
                ".rRRRRRRRRr.", ".rRRRRRRRRr.", ".rrrrrrrrrr.", ".rWLLLLLLLr.", "..rrrrrrrrr.", "............"],
        .disk: ["............", ".bbbbbbbbbb.", ".bBLLLLLBBb.", ".bBLLkkLBBb.", ".bBLLkkLBBb.", ".bBBBBBBBBb.",
                ".bBWWWWWWBb.", ".bBWDDDDWBb.", ".bBWWWWWWBb.", ".bBWDDDDWBb.", ".bbbbbbbbbb.", "............"],
        .star: [".....yy.....", "....yYYy....", "....yYYy....", "yyyyYWYYyyyy", "yYYYWYYYYYYy", ".yYYYYYYYYy.",
                "..yYYYYYYy..", "..yYYYYYYy..", ".yYYYyyYYYy.", ".yYYy..yYYy.", ".yyy....yyy.", "............"],
        .grid: ["............", ".EEEE..BBBB.", ".EEEE..BBBB.", ".EEEE..BBBB.", ".eeee..bbbb.", "............",
                "............", ".YYYY..RRRR.", ".YYYY..RRRR.", ".YYYY..RRRR.", ".yyyy..rrrr.", "............"],
        .jump: ["............", ".....WW.....", "....WWWW....", "...WWWWWW...", "..WWWWWWWW..", ".WWWWWWWWWW.",
                "....WWWW....", "....WWWW....", "....WWWW....", "....LLLL....", "............", "............"],
        .diagonal: ["............", ".WWWWWWWW...", ".WWWWWWW....", ".WWWWWW.....", ".WWWWWWW....", ".WWWWWWWW...",
                    ".WWW.WWWWW..", ".LL...WWWWL.", ".L.....WWL..", "........L...", "............", "............"],
        .sneak: ["............", "....LLLL....", "....WWWW....", "....WWWW....", ".WWWWWWWWWW.", "..WWWWWWWW..",
                 "...WWWWWW...", "....WWWW....", ".....WW.....", "............", ".LLLLLLLLLL.", "............"],
        .sprint: ["............", ".WW...WW....", ".WWW..WWW...", "..WWW..WWW..", "...WWW..WWW.", "....WWW..WWW",
                  "....WWW..WWW", "...WWW..WWW.", "..WWW..WWW..", ".LLL..LLL...", ".LL...LL....", "............"],
        .sword: [".........kkk", "........kCCk", ".......kCWCk", "......kCWCk.", ".....kCWCk..", ".kk.kCWCk...",
                 ".kckkWCk....", "..kckCk.....", "...kckk.....", "..kNkcck....", ".kNk.kkk....", ".kk........."],
        .menu: ["............", "............", ".WWWWWWWWWW.", ".LLLLLLLLLL.", "............", ".WWWWWWWWWW.",
                ".LLLLLLLLLL.", "............", ".WWWWWWWWWW.", ".LLLLLLLLLL.", "............", "............"],
        .chat: ["............", ".WWWWWWWWWW.", "WWWWWWWWWWWW", "WWkkkkkkkWWW", "WWWWWWWWWWWW", "WWkkkkkWWWWW",
                "WWWWWWWWWWWW", ".LLLLLLLLLL.", "..LLL.......", "..LL........", "..L.........", "............"],
        .camera: ["............", "...LLLL.....", ".LLLLLLLLLL.", "LGGGGGGGGRGL", "LGGkkkkGGGGL", "LGkbBBbkGGGL",
                  "LGkBWBBkGGGL", "LGkbBBbkGGGL", "LGGkkkkGGGGL", "DDDDDDDDDDDD", "............", "............"],
        .drop: ["....EEEE....", "....NTNN....", "....NNNn....", "............", ".....WW.....", ".....WW.....",
                "..WWWWWWWW..", "...WWWWWW...", "....WWWW....", ".....WW.....", "............", ".GGGGGGGGGG."],
        .gamepad: ["............", "............", "..LLLLLLLL..", ".LLLLLLLLLL.", "LLLkLLLLRLLL", "LLkkkLLYLELL",
                   "LLLkLLLLBLLL", "LLLLLLLLLLLL", "LLLGGGGGGLLL", "GGG......GGG", ".G........G.", "............"],
        .search: ["..GGGG......", ".GCCCCG.....", "GCWCCCCG....", "GCWCCCCG....", "GCCCCCCG....", "GCCCCCCG....",
                  ".GCCCCG.....", "..GGGGNN....", "......NNN...", ".......NNN..", "........NNn.", ".........nn."],
        .check: ["............", "..........EE", ".........EEE", "........EEEe", ".......EEEe.", "EE....EEEe..",
                 "EEE..EEEe...", "eEEEEEEe....", ".eEEEEe.....", "..eEEe......", "...ee.......", "............"],
        .cross: ["............", ".RR......RR.", ".RRR....RRR.", "..RRR..RRR..", "...RRRRRR...", "....RRRR....",
                 "....RRRR....", "...RRRRRR...", "..RRR..RRR..", ".rrr....rrr.", ".rr......rr.", "............"],
        .warning: ["............", ".....YY.....", "....YYYY....", "....YkkY....", "...YYkkYY...", "...YYkkYY...",
                   "..YYYkkYYY..", "..YYYYYYYY..", ".YYYYkkYYYY.", ".YYYYkkYYYY.", "yyyyyyyyyyyy", "............"],
        .trash: ["....GGGG....", ".LLLLLLLLLL.", "............", "..GGGGGGGG..", "..GDGDDGDG..", "..GDGDDGDG..",
                 "..GDGDDGDG..", "..GDGDDGDG..", "..GDGDDGDG..", "..GDGDDGDG..", "..DDDDDDDD..", "............"],
        .download: ["....WWWW....", "....WWWW....", "....WWWW....", "....WWWW....", ".WWWWWWWWWW.", "..WWWWWWWW..",
                    "...WWWWWW...", "....WWWW....", ".....WW.....", "L..........L", "L..........L", "LLLLLLLLLLLL"],
        .play: ["............", "..WW........", "..WWWW......", "..WWWWWW....", "..WWWWWWWW..", "..WWWWWWWWWW",
                "..LLLLLLLLLL", "..LLLLLLLL..", "..LLLLLL....", "..LLLL......", "..LL........", "............"],
        .key: ["............", "............", ".yyyy.......", "yYYYYy......", "yY..Yyyyyyyy", "yY..YYYYYYYY",
               "yYYYYyyyYyYy", ".yyyy...Y.Y.", "............", "............", "............", "............"],
        .clock: ["...yyyyyy...", "..yYYYYYYy..", ".yYWWWWWWYy.", "yYWWWkWWWWYy", "yYWWWkWWWWYy", "yYWWWkWWWWYy",
                 "yYWWWkkkkWYy", "yYWWWWWWWWYy", "yYWWWWWWWWYy", ".yYWWWWWWYy.", "..yYYYYYYy..", "...yyyyyy..."],
        .globe: ["...bbbbbb...", "..bBBEEBBb..", ".bBEEEEBBBb.", "bBEEEEEBBBBb", "bBBEEEBBEEBb", "bBBBEBBEEEEb",
                 "bBBBBBBEEEEb", "bBEBBBBBEEBb", "bBEEBBBBEBBb", ".bEEEBBBBBb.", "..bEBBBBBb..", "...bbbbbb..."],
        .memory: ["............", "..G.G..G.G..", ".eeeeeeeeee.", "GeEEEEEEEEeG", ".eEkkkkkkEe.", "GeEkkkkkkEeG",
                  "GeEkkkkkkEeG", ".eEkkkkkkEe.", "GeEEEEEEEEeG", ".eeeeeeeeee.", "..G.G..G.G..", "............"],
        .recycle: ["............", "...EEEEEE.E.", "..EEEEEEEEE.", ".EE.....EEE.", ".EE....EEEE.", "............",
                   "............", ".eeee....ee.", ".eee.....ee.", ".eeeeeeeee..", ".e.eeeeee...", "............"],
        .mouse: ["............", "...LLLLLL...", "..LLLkkLLL..", "..LLLkkLLL..", "..LLLkkLLL..", "..DDDDDDDD..",
                 "..LLLLLLLL..", "..LLLLLLLL..", "..LLLLLLLL..", "..GLLLLLLG..", "...GGGGGG...", "............"],
        .rocket: [".....RR.....", "....RRRR....", "....LWWL....", "...LWWWWL...", "...LWBBWL...", "...LWBBWL...",
                  "...LWWWWL...", "..RLWWWWLR..", ".RRLWWWWLRR.", ".Rr.OOOO.rR.", ".....YY.....", ".....OO....."],
        .cloud: ["............", "............", "....WWWW....", "...WWWWWW...", "...WWWWWWWW.", ".WWWWWWWWWWW",
                 "WWWWWWWWWWWW", "WWWWWWWWWWWW", "LLLLLLLLLLLL", "............", "............", "............"],
        .monitor: ["............", "GGGGGGGGGGGG", "GbbbbbbbbbbG", "GbBBBBBBBBbG", "GbBWBBBBBBbG", "GbBBBBBBBBbG",
                   "GbbbbbbbbbbG", "GGGGGGGGGGGG", "....DDDD....", "....DDDD....", "..GGGGGGGG..", "............"],
        .resize: ["WWWWW...WWWW", "WWW......WWW", "WWWW....WWWW", "W.WWW..WWW.W", "W..WW..WW...", "............",
                  "............", "W..WW..WW...", "W.WWW..WWW.W", "WWWW....WWWW", "WWW......WWW", "WWWW...WWWWW"],
        .ice: ["............", ".CCCCCCCCCC.", ".CWWCCCCCcC.", ".CWCCCCCcCC.", ".CCCCWCCCCC.", ".CCCWCCCCCC.",
               ".CCWCCCCWCC.", ".CCCCCCWCCC.", ".CcCCCWCCCC.", ".CCcCCCCCcC.", ".cccccccccc.", "............"],
        .joystick: ["....RRRR....", "...RWRRRR...", "...RRRRRr...", "....rrrr....", ".....GG.....", ".....GG.....",
                    ".....GG.....", "..DDDDDDDD..", ".DDDDDDDRRD.", ".DDDDDDDRRD.", ".kkkkkkkkkk.", "............"],
        .lava: ["............", ".rrOOrrrrrr.", ".rOYOrrrOOr.", ".rrOOrrOYYO.", ".rrrrrrOYOr.", ".rOOrrrrOrr.",
                ".OYYOrrrrrr.", ".rOYOrrOOrr.", ".rrOrrOYYOr.", ".rrrrrrOOrr.", ".rrrrrrrrrr.", "............"],
        .puzzle: ["....EEE.....", "....EEE.....", ".EEEEEEEEE..", ".EEEEEEEEE..", ".EEEEEEEEEEE", ".EEEEEEEEEEE",
                  ".EEEEEEEEEEE", ".EEEEEEEEE..", ".EEEEEEEEE..", ".eeeeeeeee..", "............", "............"],
        .painting: ["nnnnnnnnnnnn", "nCCCCCCCCCCn", "nCCCCCCCYYCn", "nCCWWCCCYYCn", "nCCCCCCCCCCn", "nCCCGCCCCCCn",
                    "nCCGGGCCGCCn", "nCGGGGGGGGCn", "nEEEEEEEEEEn", "nEEeEEEEeEEn", "nnnnnnnnnnnn", "............"],
        .potion: ["....NNNN....", "....LLLL....", ".....LL.....", ".....LL.....", "....LppL....", "...LPPPPL...",
                  "..LPPWPPPL..", "..LPWPPPPL..", "..LPPPPPPL..", "..LPPPPPPL..", "...LLLLLL...", "............"],
        .map: ["............", "TTTTTTTTTTTT", "TTTEETTTBBTT", "TEEEETTBBBTT", "TTEETTTTBBTT", "TTTTRTTTTTTT",
               "TTTRTRTTTTTT", "TBTTTTRTTETT", "TBBTTTTRTEET", "TBBTTTTTTTTT", "NNNNNNNNNNNN", "............"],
        .back: ["............", "......WW....", ".....WWW....", "....WWW.....", "...WWW......", "..WWW.......",
                "..WWW.......", "...WWW......", "....WWW.....", ".....WWW....", "......WW....", "............"],
        .forward: ["............", "....GG......", "....GGG.....", ".....GGG....", "......GGG...", ".......GGG..",
                   ".......GGG..", "......GGG...", ".....GGG....", "....GGG.....", "....GG......", "............"],
        .person: ["............", "....LLLL....", "...LLLLLL...", "...LLLLLL...", "...LLLLLL...", "....LLLL....",
                  "............", "..LLLLLLLL..", ".LLLLLLLLLL.", ".LLLLLLLLLL.", ".GGGGGGGGGG.", "............"],
        .gear: [".....LL.....", ".LL.LLLL.LL.", ".LLLLLLLLLL.", "..LLLLLLLL..", ".LLLGkkGLLL.", "LLLLk..kLLLL",
                "LLLLk..kLLLL", ".LLLGkkGLLL.", "..LLLLLLLL..", ".GGLLLLLLGG.", ".GG.GGGG.GG.", ".....GG....."],
        .signal: ["..........EE", "..........EE", ".......EE.EE", ".......EE.EE", ".......EE.EE", "....EE.EE.EE",
                  "....EE.EE.EE", "....EE.EE.EE", ".EE.EE.EE.EE", ".EE.EE.EE.EE", ".ee.ee.ee.ee", "............"],
        .copy: ["............", "...WWWWWWWW.", "...WLLLLLLW.", "...WLLLLLLW.", ".GGGGGGGGLW.", ".GWWWWWWGLW.",
                ".GWkkkkWGLW.", ".GWWWWWWGLW.", ".GWkkkkWGWW.", ".GWWWWWWG...", ".GGGGGGGG...", "............"],
        .info: ["............", "...BBBBBB...", "..BBBWWBBB..", ".BBBBWWBBBB.", ".BBBBBBBBBB.", ".BBBWWWBBBB.",
                ".BBBBWWBBBB.", ".BBBBWWBBBB.", ".BBBWWWWBBB.", "..bbbbbbbb..", "...bbbbbb...", "............"],
        .sleep: ["............", ".CCCCCC.....", "....CC......", "...CC.......", "..CC........", ".CCCCCC.....",
                 "............", "......WWWW..", "........W...", ".......W....", "......WWWW..", "............"],
        .bolt: ["......YYYY..", ".....YYYY...", "....YYYY....", "...YYYY.....", "..YYYYYYYY..", ".....YYYY...",
                "....YYYY....", "...YYYY.....", "...YYY......", "..YYY.......", "..yy........", "............"],
        .sound: ["............", ".....WW.....", "....WWW..C..", ".WWWWWW...C.", ".WWWWWW.C.C.", ".WWWWWW.C.C.",
                 ".WWWWWW.C.C.", ".WWWWWW.C.C.", ".LLLLLL...C.", "....LLL..C..", ".....LL.....", "............"],
        .more: ["............", "............", "............", "............", ".WW..WW..WW.", ".WW..WW..WW.",
                ".LL..LL..LL.", "............", "............", "............", "............", "............"],
        .plus: ["............", ".....WW.....", ".....WW.....", ".....WW.....", ".....WW.....", ".WWWWWWWWWW.",
                ".LLLLLLLLLL.", ".....LL.....", ".....LL.....", ".....LL.....", ".....LL.....", "............"],
        .minus: ["............", "............", "............", "............", "............", ".WWWWWWWWWW.",
                 ".LLLLLLLLLL.", "............", "............", "............", "............", "............"],
    ]
}
