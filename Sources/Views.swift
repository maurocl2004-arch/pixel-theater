import Foundation

/// How a window is made: with a bar in the middle, with four panes, in one piece, with an arch, or round.
enum Pane { case double, cross, whole, arch, round }

/// What you see through the windows. Every view is 16 pixels wide and stands on the sill; a dot is the sky.
enum Views {
    /// The colours by day. `i` is glass that lights up at night, `y` and `L` are always on.
    static let colors: [Character: UInt32] = [
        "g": 0x5DAA55, "G": 0x2F7A45, "l": 0x9AD67E, "b": 0x4A9BD4, "B": 0x9AD3F2, "s": 0xEBD59C, "w": 0xF6F3EA, "W": 0xC3C8D2, "r": 0xD6455D, "R": 0x9E3F3C, "o": 0xF08A3C,
        "y": 0xFFD95A, "n": 0x9A6238, "N": 0x5E3620, "k": 0x2A2833, "m": 0x9AA6BE, "M": 0x6E7890, "c": 0x8DB0C6, "p": 0xF29AB8, "v": 0x8A5BA8, "t": 0x3F8F8A, "i": 0xBFE3F5, "L": 0xFFFBEA,
    ]

    private static func read(_ art: String) -> [[Character]] { art.split(separator: "\n").map(Array.init) }

    /// One for every kind of project, with the window that suits it.
    static let themed: [Theme: (pane: Pane, art: [[Character]])] = [
        // White letters on a hill
        .film: (.whole, read("""
        ......gggg......
        ...gggggggggg...
        .gggggggggggggg.
        gLLLgLgLgggLgggL
        gLgggLgLgggLLgLL
        gLLggLgLgggLgLgL
        gLgggLgLLLgLgggL
        gggggggggggggggg
        GgggGGgggGggGGgg
        GGgGGGGgGGGGGGGG
        """)),
        // The theatre across the street
        .stage: (.arch, read("""
        ......yyyy......
        .....yrrrry.....
        ..RRRRRRRRRRRR..
        ..ywywywywywyw..
        ..wkkwkwkkkwkw..
        ..wywywywywywy..
        ..RRRRRRRRRRRR..
        ..RiiRrnnrRiiR..
        ..RiiRrnnrRiiR..
        ..RRRRrnnrRRRR..
        MMMMMMrrrrMMMMMM
        """)),
        // A concert in the park
        .music: (.whole, read("""
        .kkkkkkkkkkkkkk.
        .kyrkkykkbkkpyk.
        .kkrrkyykbbkpkk.
        .kkkrrkykkbpkkk.
        .kkkkwkkkkwkkkk.
        .kkkrrrkkbbbkkk.
        .kkkkNkkkkNkkkk.
        .oooooooooooooo.
        .s..n.s..n..s.n.
        .n.sn.n.sn.sn.n.
        tnnpnnvnnrnnbnnt
        """)),
        // A market
        .food: (.cross, read("""
        ....RRR....ccc..
        ...RRRRR..ccccc.
        ...wiwiw..wiwiw.
        .rwrwrwr.gwgwgwg
        .rwrwrwr.gwgwgwg
        .n..s..n.n..N..n
        .n.www.n.n.vvv.n
        .nroroon.nglglgn
        .nnnnnnn.nnnnnnn
        .n.....n.n.....n
        ssWssssWsssWssss
        """)),
        // Snow on the mountains, upside down in the lake
        .photo: (.whole, read("""
        .....w..........
        ....www....w....
        ...wwwmm..wwm...
        ..mwmmmmmwwmmm..
        .mmmMmmmmmmMmmm.
        mmMMMmmmmMMMMmmm
        GGMGGGMMGGGMGGGG
        BBBBBBBBBBBBBBBB
        bmmbbbmmmmbbmmmb
        bbmbbbbmmbbbbmbb
        bbbbBBbbbbbbBbbb
        """)),
        // The beach
        .travel: (.round, read("""
        ....GGG.GG......
        ...GgGGGGgG.....
        ..Gg.GnGG.gG....
        ..G..Gn.G..w....
        ......n....ww...
        .....n.....www..
        .....n....rrrr..
        bbbbbnbbbbBrrbbb
        BBbbbnbBBbbbbbBb
        bbbbsnssbbbbbbbb
        ssssssssssssbbbb
        ssssrwrwssssssss
        ssssssssssssssss
        """)),
        // A castle with the bridge down
        .game: (.arch, read("""
        ..rr...rr...rr..
        ..k....k....k...
        .M.M..M.M..M.M..
        .MMM.MMMMM.MMM..
        .MiM.MMiMM.MiM..
        .MMMMMMMMMMMMM..
        .MmMMMNNNMMmMM..
        .MMMMNNNNNMMMM..
        .MMmMNNNNNMmMM..
        gbbbbbnnnbbbbbgg
        gggggnnnnnggggGg
        """)),
        // Shops
        .shop: (.double, read("""
        .ppppp..........
        .pipip..tttttttt
        .ppppp..titttitt
        .pipip..tttttttt
        .ppppp..twwwwwwt
        .wwwww..twkwkkwt
        rwrwrwr.ywywywyw
        piiiiip.tiiiiiit
        pirriNp.tibbyiNt
        pirriNp.tibbyiNt
        WWWWWWWWWWWWWWWW
        """)),
        // A windmill and rows of tulips
        .garden: (.whole, read("""
        ..R.....R.......
        ..RR...RR.......
        ...RR.RR........
        ....RkR.........
        ...RRnRR........
        ..RRnnnRR.......
        ..R.nin.R....GG.
        ....nnn.....GGGG
        ggggnNngggggggNg
        rrrrrrrrrrrrrrrr
        yyyyyyyyyyyyyyyy
        pppppppppppppppp
        """)),
        // Towers of glass
        .money: (.whole, read("""
        .......k........
        ......ttt.......
        ......tit...bb..
        ..ccc.ttt..bbbb.
        ..cic.tit..bibb.
        ..ccc.ttt..bbib.
        ..cic.tit..bibb.
        MMccc.tttMMbbib.
        MicicMtitMibibbM
        MMcccMtttMMbbibM
        MicicMtitMibibbM
        MMcccMtttMMbbbbM
        """)),
        // Ready to take off
        .robot: (.round, read("""
        .......r........
        ......rrr.......
        ......www..oo...
        ......wbw..o....
        ......www.oo....
        ......wWw..o....
        ......rrr.oo....
        ......wWw..o....
        .....rwWwr.o....
        .....rwwwroo....
        ....MMkykMMMM...
        ssssMMMMMMMMssss
        ssssssssssssssss
        """)),
        // Houses in every colour
        .design: (.double, read("""
        ..r........pp...
        .rrr..y...pppp..
        rrrrryyy.pppppp.
        ririryyyttpippip
        rrrrryiytttppppp
        ririryyytittpipi
        rrrrryiyttttpppp
        ririryyytitipipi
        rrrrryyyttttpppp
        rrNrryNytNttppNp
        MMMMMMMMMMMMMMMM
        bbBbbbbbBBbbbbBb
        """)),
        // The park, with a duck
        .plain: (.arch, read("""
        ....ggg.........
        ...gglgg....ll..
        ..glgggggg.llll.
        ..gggggggglllgll
        ...ggNggg..llll.
        .....N......N...
        .....N.nnnn.N...
        llllNNlnlnnlNlll
        gggggggggggggggg
        ggbbbbbywbbbbggg
        gbbBBbbwwwbBbbbg
        gggbbbbbbbbbbggg
        """)),
    ]

    /// Around the rest of the building, four for every part of it: the office, the corridor, where it is low, and twice the stairs, where only
    /// the ten pixels in the middle fit.
    static let others: [[[Character]]] = [
        // A Ferris wheel
        """
        .....rLLLy......
        ...bL..L..Lr....
        ...L.L.L.L.L....
        ..L...LLL...L...
        ..yLLLLkLLLLb...
        ..L...LLL...L...
        ...L.L.L.L.L....
        ...rLM.L.MLy....
        .....MLLLM......
        .....M...M......
        ggggMgggggMggggg
        GggggggGggggggGg
        """,
        // A train on its way
        """
        .....m..........
        ....wmm....m....
        ...wmmmm..mmm...
        ..mmmmmmmmmmmmm.
        .yyyyyyyyyyyyy..
        .yiiyiiyiiyiiyy.
        .bbbbbbbbbbbbbb.
        nnnnnnnnnnnnnnnn
        nnggnnnggnnnggnn
        nggggnggggnggggn
        nggggnggggnggggn
        GGgggGggggGgggGG
        """,
        // A cathedral
        """
        .......k........
        .......M........
        ......MMM.......
        ......MiM.......
        ......MMM.......
        .....MMyMM......
        .....MyyyM......
        .....MMyMM......
        .RRR.MiMiMRRRRR.
        RRRRRMMMMMRRRRRR
        wiwiwMiMiMmimimi
        wwwwwMMNMMmmmmmm
        """,
        // Balloons
        """
        ...rrr..........
        ..rwrwr...yy....
        ..rwrwr..yoyo...
        ...rwr...yoyo...
        ....n.....yy....
        ....n.....n.....
        .............bb.
        ......vv.....bb.
        ......vv.....n..
        ......n....lll..
        llllll..llllllll
        gggggggggggggggg
        """,
        // The harbour
        """
        ..........r.....
        ..oooooo..r.....
        ..o.oo....ww....
        ..o.oo...wwww...
        ..k.oo...wiiw...
        ....ootryowwww..
        ....ootryowwww..
        .kkkkkkkkkkkkkk.
        ..RRRRRRRRRRRR..
        bbbRRRRRRRRRRbbb
        bBBbbbbbbBBbbbbb
        bbbbbBbbbbbbbBBb
        """,
        // The neighbours: somebody waves, and so does the cat
        """
        RRRRRRRRRRRRRRRR
        RwwwwwwRRwwwwwwR
        RwyNNywRRwyyyywR
        RwysspwRRwyyyywR
        RwyrrswRRwkykywR
        RwyrryyRRwkkkywR
        RwrrrrwRRwkkkkwR
        wwwwwwwwwwwwwwww
        RRRRRRRRRglglglR
        RRRoRRRRRnnnnnnR
        RRRRRRRoRRRRRRRR
        """,
        // A giraffe looks in
        """
        ......N.N.......
        .....snsns......
        ....ssskss......
        ...ssssssss.....
        ...pssssns......
        ......ssss......
        ......snss......
        ......sssns.....
        ......nssss.....
        ......ssnss.....
        GGGG..sssssn.GGG
        GgGGG.nssnssGGgG
        """,
        // Washing on the line
        """
        RRR..........RRR
        RRRR........RRRR
        www..........www
        wiwkkkkkkkkkkwiw
        wiw.rr.ww.bb.wiw
        www.rr.ww.bb.www
        www.rr....bb.www
        wiwkkkkkkkkkkwiw
        wiw.y.ppp.oo.wiw
        www.y.ppp.oo.www
        wNw..........wNw
        MMMMMMMMMMMMMMMM
        """,
        // Somebody is building
        """
        ...k............
        ..ooooooooooooo.
        .WWo..o.....k...
        ......o.....k...
        ......o....rrr..
        ......o.........
        ..nnnnonnn......
        ..n.n.o.nn......
        ..MMMMoMMM..ccc.
        ..MiMMoMiM..cic.
        ccMMMMoMMMccccc.
        ciMiMMoMiMciccic
        """,
        // A bridge
        """
        ...y........y...
        ...r........r...
        ..rrr......rrr..
        .r.r.r....r.r.r.
        r..r..r..r..r..r
        r..r..rrrr..r..r
        rrrrrrrrrrrrrrrr
        ...r........r...
        ...r...w....r...
        bbbrbbbwwbbbrbbb
        bBBRbbnnnnbbRbBb
        bbbbbbbbbbbBBbbb
        """,
        // A lighthouse
        """
        ......rrr.......
        .....yyyyy......
        ......kkk.......
        ......www.......
        ......rrr.......
        ......www....w..
        ......rrr...w.w.
        .....wwwww......
        .....rrrrr......
        ....MMwNwMM.....
        bbbMMMMMMMMMbbbb
        bBBbMMmMMMmbbBbb
        bbbbbbBBbbbbbbbb
        """,
        // The window cleaner
        """
        ....k......k....
        ....k.bbbb.k....
        ....kbbbbbbk....
        .yyyk.skks.k....
        ...ok.ssss.k....
        ...ookooookk....
        ....oooooook....
        ....k.oooook....
        ....k.bbbb.k....
        ..nnnnnnnnnnnn..
        ................
        cc.ccc.cc..ccc.c
        """,
        // A roller coaster
        """
        ...ybg..........
        ..rrrrr.........
        .rrW.Wrr....rrr.
        .rWW.WWrr..rrWrr
        rrWW.WWWrrrrWWWr
        rWWWWWWWWrrWWWWW
        rW.W.W.W.W.W.W.W
        rWWWWWWWWWWWWWWW
        rW.W.W.W.W.W.W.W
        gggggggggggggggg
        gGggggGggggggGgg
        """,
        // Cows
        """
        ..........RRR...
        .........RRRRR..
        llll.....wwiww..
        lllllllllwwNwwll
        gggggggggggggggg
        gkwwkkwwkggggggg
        gwwkkwwwpgkwwkwk
        gwwwwwwgggwwkkwp
        gkggggkgggkggkgg
        ggglgggggggggggl
        """,
        // Something from very far away
        """
        ......llll......
        .....lGllGl.....
        ...MMMMMMMMMM...
        ..MMyMMrMMyMMM..
        ....MMMMMMMM....
        ......yyyy......
        ......y..y......
        .....yywwyy.....
        .....y.kw.y.....
        gggggggwwggggggg
        gGggggywwygggGgg
        gggggggggggggggg
        """,
        // A deer between the trees
        """
        ..G..........G..
        ..G.........GGG.
        .GGG........GGG.
        .GGG.N..N..GGGGG
        GGGGGNNNN...GGG.
        .GGG..nn...GGGGG
        GGGGGnnkn..GGGGG
        ..N...nnnnnn.N..
        llNllllnnnnwlNll
        gggggggnnnnggggg
        ggglgggnggngglgg
        gggggggNggNggggg
        """,
        // A match
        """
        ..cwcrcwcbcwcrc.
        .crcwcbcrcwcrcwc
        wrwbwrwbwrwbwrwb
        kkkykkkykkkykkky
        gggggggggggggggg
        ggsggggggsgggLLL
        ggrgggwggbggLggL
        ggNggggggNggLggL
        gggggsggggggLggL
        gsgggrggsgggLggL
        grgggNggbggggggg
        gNggggggNggggggg
        """,
        // The bus
        """
        RRRRoooopppptttt
        RiiRoiiopiiptiit
        RRRRoooopppptttt
        RiiRrrrrrrrrrrit
        RRRRriiriiriirtt
        NRRRrrrrrrrrrrNt
        NRRRrwwwwwwwwrNt
        MMMMrkkrrrrkkrMM
        kkkkkkkkkkkkkkkk
        kwwkkwwkkwwkkwwk
        """,
        // A tower of iron
        """
        .......y........
        .......n........
        .......n........
        ......nnn.......
        ......n.n.......
        ......nyn.......
        .....nn.nn......
        .....nynyn......
        ....nn...nn.....
        ....nynynyn.....
        ...nn.....nn....
        ggnnngggggnnnggg
        """,
        // Somebody big on a tower
        """
        ......NNN.......
        .....NNNNN......
        ..N..NsksNp.....
        ..NN.NsssNNp....
        ...NNNNNNNNN....
        .....NNNNN.N....
        .....NNNNN......
        ....MNNMNNM.....
        ....MiMiMiM.....
        ....MMMMMMM.....
        cc..MiMiMiM.ccc.
        ciccMMMMMMMccicc
        """,
    ].map(read)

    /// Five offices in a row have nothing twice. High stairs have more than two windows and borrow a view from further on.
    static func other(_ part: Int, _ place: Int) -> [[Character]] { others[(part + place / 4 * 2) % 5 * 4 + (place < 4 ? place : 2 + place % 2)] }
}

extension Scene {
    /// `sun` is for one window in a room: that one has the sun or the moon.
    mutating func window(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ pane: Pane, _ view: [[Character]], _ daylight: Daylight, frame: UInt32 = Scene.white, sun: Bool = false) {
        let night = daylight == .night
        // How much is missing left and right on every row.
        let inset = (0..<h).map { j -> Int in
            let high = pane == .round ? Double(h) / 2 : pane == .arch ? Double(w) / 3 : 0, up = high - Double(j) - 0.5
            guard pane == .round || up > 0 else { return 0 }
            return Int((Double(w) / 2 * (1 - (max(0, 1 - up * up / high / high)).squareRoot())).rounded())
        }
        for (j, cut) in inset.enumerated() { rect(x + cut - 1, y + j, w - 2 * cut + 2, 1, Scene.line); rect(x + cut, y + j - 1, w - 2 * cut, 3, Scene.line) }
        for (j, cut) in inset.enumerated() { rect(x + cut, y + j, w - 2 * cut, 1, frame) }

        let sky: [UInt32] = night ? [0x1A2348, 0x27335C, 0x34427A] : daylight == .day ? [0x9FD6F2, 0xB8E2F7, 0xD6F0FB] : [0xE98A6A, 0xF6A878, 0xFBD08E]
        let left = (16 - (w - 2)) / 2, cloud = view.count * 3 % 7
        for j in 1..<h - 1 {
            let cut = max(inset[j - 1], inset[j], inset[j + 1]) + 1, row = j - (h - 1) + view.count
            for i in cut..<max(cut, w - cut) {
                var color = sky[(j - 1) * 3 / (h - 2)]
                if night, (i * 7 + j * 11 + cloud) % 23 == 0 { color = 0xF6EFC8 }
                if !night, j == 3 && (cloud + 2..<cloud + 5).contains(i) || j == 4 && (cloud + 1..<cloud + 7).contains(i) { color = Scene.white }
                let high = night || daylight == .day ? 2 : 5
                if sun, (w - 7..<w - 3).contains(i), (high..<high + (night ? 3 : 4)).contains(j) { color = night ? (i == w - 7 ? color : 0xF6EFC8) : daylight == .day ? 0xFFD95A : 0xF0603C }
                if row >= 0, let key = view[row][safe: i - 1 + left], let day = Views.colors[key] {
                    color = key == "y" || key == "L" ? day : night ? (key == "i" ? 0xFFD95A : Scene.mix(day, 0x141C3E, 0.62)) : daylight == .day ? day : Scene.mix(day, 0xE0704A, 0.28)
                }
                dot(x + i, y + j, color)
            }
        }
        let middle = x + w / 2 - 1
        if pane == .double || pane == .cross { rect(middle, y + 1, 1, h - 2, frame); rect(middle + 1, y + 1, 1, h - 2, Scene.shade(frame, 0.8)) }
        if pane == .cross { rect(x + 1, y + h / 2 - 1, w - 2, 1, frame) }
        if pane != .round { block(x - 1, y + h, w + 2, 1, frame) }
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
