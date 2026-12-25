import Foundation

enum DemoData {

    // MARK: - TV

    static let tvGenres: [Genre] = [
        Genre(id: "g1", title: "FRANCE UHD/FHD/HD"),
        Genre(id: "g2", title: "FRANCE HEVC"),
        Genre(id: "g3", title: "FRANCE SD (BAS DEBIT)"),
        Genre(id: "g4", title: "FRANCE SPORT"),
        Genre(id: "g5", title: "FRANCE JEUNESSE"),
        Genre(id: "g6", title: "FRANCE INFOS"),
        Genre(id: "g7", title: "LIGUE 1+"),
        Genre(id: "g8", title: "DAZN FRANCE"),
        Genre(id: "g9", title: "DISNEY+ FRANCE"),
        Genre(id: "g10", title: "PPV DAZN FRANCE"),
    ]

    private static let channelDefs: [(String, String, String)] = [
        ("g1", "FR | TF1 FHD", "TF1"),
        ("g1", "FR | TF1 HD", "TF1"),
        ("g1", "FR | TF1 SD", "TF1"),
        ("g1", "FR | TF1 4K", "TF1"),
        ("g1", "FR | FRANCE 2 UHD", "2"),
        ("g1", "FR | FRANCE 2 FHD", "2"),
        ("g1", "FR | FRANCE 2 HD", "2"),
        ("g1", "FR | FRANCE 3", "3"),
        ("g1", "FR | FRANCE 4", "4"),
        ("g1", "FR | FRANCE 5", "5"),
        ("g1", "FR | M6", "M6"),
        ("g1", "FR | M6 HD", "M6"),
        ("g1", "FR | W9", "W9"),
        ("g1", "FR | TMC", "TMC"),
        ("g1", "FR | TFX", "TFX"),
        ("g1", "FR | TF1 SERIES", "TF1"),
        ("g1", "FR | 6TER", "6TER"),
        ("g1", "FR | RTL9", "RTL9"),
        ("g1", "FR | PARIS PREMIERE", "PP"),
        ("g2", "FR | FRANCE 2 HEVC", "2"),
        ("g2", "FR | TF1 HEVC", "TF1"),
        ("g2", "FR | M6 HEVC", "M6"),
        ("g2", "FR | FRANCE 3 HEVC", "3"),
        ("g2", "FR | FRANCE 5 HEVC", "5"),
        ("g2", "FR | ARTE HEVC", "ARTE"),
        ("g3", "FR | TF1 SD", "TF1"),
        ("g3", "FR | FRANCE 2 SD", "2"),
        ("g3", "FR | M6 SD", "M6"),
        ("g3", "FR | FRANCE 3 SD", "3"),
        ("g3", "FR | W9 SD", "W9"),
        ("g3", "FR | TMC SD", "TMC"),
        ("g4", "FR | CANAL+ SPORT", "C+"),
        ("g4", "FR | RMC SPORT 1", "RMC"),
        ("g4", "FR | RMC SPORT 2", "RMC"),
        ("g4", "FR | BEIN SPORTS 1", "beIN"),
        ("g4", "FR | BEIN SPORTS 2", "beIN"),
        ("g4", "FR | EUROSPORT 1", "E1"),
        ("g4", "FR | EUROSPORT 2", "E2"),
        ("g4", "FR | L'EQUIPE", "LE"),
        ("g4", "FR | RMC SPORT NEWS", "RMC"),
        ("g5", "FR | GULLI", "GULLI"),
        ("g5", "FR | DISNEY CHANNEL", "DC"),
        ("g5", "FR | NICKELODEON", "NICK"),
        ("g5", "FR | NICKELODEON JUNIOR", "NJ"),
        ("g5", "FR | CARTOON NETWORK", "CN"),
        ("g5", "FR | BOOMERANG", "BOOM"),
        ("g5", "FR | TFOU MAX", "TFOU"),
        ("g5", "FR | PIWI+", "PIWI"),
        ("g6", "FR | BFM TV", "BFM"),
        ("g6", "FR | CNEWS", "CNEWS"),
        ("g6", "FR | LCI", "LCI"),
        ("g6", "FR | FRANCE INFO", "FI"),
        ("g6", "FR | FRANCE 24", "F24"),
        ("g6", "FR | ARTE", "ARTE"),
        ("g6", "FR | TV5 MONDE", "TV5"),
        ("g6", "FR | LCP", "LCP"),
        ("g7", "FR | LIGUE 1+", "L1+"),
        ("g7", "FR | LIGUE 1+ 2", "L1+"),
        ("g8", "FR | DAZN 1", "DAZN"),
        ("g8", "FR | DAZN 2", "DAZN"),
        ("g8", "FR | DAZN 3", "DAZN"),
        ("g9", "FR | DISNEY+ 1", "D+"),
        ("g9", "FR | DISNEY+ 2", "D+"),
        ("g9", "FR | DISNEY+ 3", "D+"),
        ("g10", "FR | PPV DAZN 1", "PPV"),
        ("g10", "FR | PPV DAZN 2", "PPV"),
        ("g10", "FR | PPV DAZN 3", "PPV"),
    ]

    static func hash(_ s: String) -> UInt32 {
        var h: UInt32 = 5381
        for b in s.utf8 { h = h &* 33 &+ UInt32(b) }
        return h
    }

    static func channels() -> [TVChannel] {
        var out: [TVChannel] = []
        for (i, d) in channelDefs.enumerated() {
            let ch = TVChannel(id: "ch\(i + 1)", name: d.1, logoText: d.2, logo: nil,
                               genreId: d.0, archive: i % 4 == 1, cmd: "demo://tv/\(i + 1)")
            out.append(ch)
        }
        return out
    }

    // MARK: - EPG

    private static let poolInfo = [
        "Bonjour ! Avec vous", "Le Journal", "L'info en continu", "Le grand débat",
        "Ligne droite", "Midi actualité", "Le 20 heures", "Face à l'actu",
        "Reportage spécial", "La semaine politique", "Édition de nuit", "L'essentiel",
    ]
    private static let poolSport = [
        "Le grand stade", "Multi-sports", "Match en direct", "Le débrief",
        "Top 14 : le résumé", "Ligue 1 : avant-match", "Cyclisme : étape du jour",
        "Tennis : tournoi ATP", "Basket : affiche du soir", "Le podium", "Football show",
    ]
    private static let poolJeunesse = [
        "Les petits aventuriers", "La bande à Perlou", "Dessins animés en série",
        "Mission sourire", "Les héros de la forêt", "Le club des curieux",
        "Atelier création", "La grande récré", "Académie des monstres",
    ]
    private static let poolDefault = [
        "Bonjour ! Avec vous", "Les Feux de l'amour", "Petits plats en équilibre",
        "Le Journal de 13h", "Tout le sport", "Plus belle la vie", "Questions pour un champion",
        "Le Meilleur Pâtissier", "Capitaine Marleau", "Camping Paradis", "Section de recherches",
        "Un si grand soleil", "Télématin", "Les 12 coups de midi", "Meurtres à…",
        "Astrid et Raphaëlle", "S.W.A.T.", "NCIS", "The Rookie", "Chicago Fire",
        "Mayday", "Top Gear", "Le monde de Jamy", "Envoyé spécial", "Le 20 heures",
        "Le grand format", "Ciné soirée", "La nuit documentaire",
    ]

    private static func pool(for genreId: String) -> [String] {
        if genreId == "g6" { return poolInfo }
        if genreId == "g4" { return poolSport }
        if genreId == "g5" { return poolJeunesse }
        return poolDefault
    }

    static func epg(for ch: TVChannel) -> [EPGProgram] {
        var seed = hash(ch.id + ch.name)
        func rnd() -> Double {
            seed = seed &* 1664525 &+ 1013904223
            return Double(seed) / Double(UInt32.max)
        }
        let pool = self.pool(for: ch.genreId)
        let dayStart = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        var t = dayStart
        let end = dayStart + 86400
        var out: [EPGProgram] = []
        var idx = Int(rnd() * Double(pool.count))
        let durations: [TimeInterval] = [30, 45, 55, 60, 60, 90, 110]
        while t < end {
            let minutes = durations[Int(rnd() * Double(durations.count)) % durations.count]
            let title = pool[idx % pool.count]
            let stop = min(t + minutes * 60, end)
            out.append(EPGProgram(start: t, stop: stop, title: title,
                                  desc: "Programme de démonstration — « \(title) », \(Int(minutes)) minutes."))
            t += minutes * 60
            idx += 1 + Int(rnd() * 2)
        }
        return out
    }

    // MARK: - VOD

    static let vodCats: [Genre] = [
        Genre(id: "vn", title: "NOUVEAUTÉS"),
        Genre(id: "netflix", title: "NETFLIX"),
        Genre(id: "prime", title: "PRIME VIDEO"),
        Genre(id: "paramount", title: "PARAMOUNT+"),
        Genre(id: "apple", title: "APPLE TV"),
        Genre(id: "top2026", title: "TOP FILMS 2026"),
        Genre(id: "top2025", title: "TOP FILMS 2025"),
        Genre(id: "top2024", title: "TOP FILMS 2024"),
        Genre(id: "top2023", title: "TOP FILMS 2023"),
        Genre(id: "top2022", title: "TOP FILMS 2022"),
        Genre(id: "top2021", title: "TOP FILMS 2021"),
    ]

    static let vodItems: [CatalogItem] = [
        CatalogItem(id: "v1", name: "De haut vol 2", year: 2026, age: "12+", genres: ["Action", "Thriller"],
                    badges: ["MULTI"], rating: "6.8", duration: 128, poster: nil, fanart: nil,
                    director: "Ajay Singh",
                    cast: "Yami Gautam Dhar, Sunny Kaushal, Shreyaa Chaudhry, Sharad Kelkar, Indraneil Sengupta, Shruti Pandey, Mark Bennington, Dhanisha Bhavsar, Alex Reece",
                    desc: "N/A", cmd: "demo://vod/1", provider: "netflix"),
        CatalogItem(id: "v2", name: "Nirvaaz", year: 2026, age: "12+", genres: ["Action", "Aventure"],
                    badges: ["MULTI"], rating: "6.4", duration: 132,
                    director: "Rohan Mehta", cast: "Arjun Kapoor, Tara Sutaria, Vikrant Massey",
                    desc: "Un ancien agent est rappelé pour une dernière mission aux confins du pays.",
                    cmd: "demo://vod/2", provider: "netflix"),
        CatalogItem(id: "v3", name: "The Chosen: The First Kings", year: 2026, age: "10+", genres: ["Drame", "Historique"],
                    badges: ["VOSTFR"], rating: "7.6", duration: 118,
                    director: "Dallas Jenkins", cast: "Shahar Isaac, Jonathan Roumie, Elizabeth Tabish",
                    desc: "Le récit des premiers rois et des origines d'une communauté.",
                    cmd: "demo://vod/3", provider: "prime"),
        CatalogItem(id: "v4", name: "Le Portrait de Dorian Gray", year: 2026, age: "12+", genres: ["Drame", "Fantastique"],
                    badges: ["VFF"], rating: "6.1", duration: 115,
                    director: "Oliver Parker", cast: "Ben Barnes, Colin Firth, Rebecca Hall",
                    desc: "Un jeune homme fait le vœu de rester éternellement jeune.",
                    cmd: "demo://vod/4", provider: "paramount"),
        CatalogItem(id: "v5", name: "Another — Beast Inside", year: 2026, age: "16+", genres: ["Horreur", "Thriller"],
                    badges: ["MULTI"], rating: "5.9", duration: 104,
                    director: "Elena Rossi", cast: "Léa Drucker, Samuel Jouy, Camille Lou",
                    desc: "Dans une maison isolée, une présence que personne ne veut nommer.",
                    cmd: "demo://vod/5", provider: "apple"),
        CatalogItem(id: "v6", name: "Je suis vivante", year: 2026, age: "12+", genres: ["Drame"],
                    badges: ["VOSTFR"], rating: "6.8", duration: 99,
                    director: "Sofia Marchetti", cast: "Alba Rohrwacher, Kim Rossi Stuart",
                    desc: "Après un accident, une femme réapprend à vivre au rythme de la mer.",
                    cmd: "demo://vod/6", provider: "prime"),
        CatalogItem(id: "v7", name: "The Snow Sister", year: 2025, age: "10+", genres: ["Drame", "Famille"],
                    badges: ["VOSTFR"], rating: "6.9", duration: 112,
                    director: "Mikkel Nørgaard", cast: "Josefine Frida Pettersen, Jakob Oftebro",
                    desc: "Un conte de Noël au cœur d'un village enneigé.",
                    cmd: "demo://vod/7", provider: "netflix"),
        CatalogItem(id: "v8", name: "Pickpocket in New York", year: 2026, age: "12+", genres: ["Comédie", "Action"],
                    badges: ["MULTI"], rating: "6.2", duration: 94,
                    director: "Marc Weber", cast: "Tomer Sisley, Camille Chamoux",
                    desc: "Un pickpocket croise la route d'une inspectrice plus rapide que lui.",
                    cmd: "demo://vod/8", provider: "paramount"),
        CatalogItem(id: "v9", name: "Krav Rocky", year: 2025, age: "12+", genres: ["Action", "Comédie"],
                    badges: ["VOSTFR"], rating: "6.0", duration: 121,
                    director: "Dana Levi", cast: "Shia LaBeouf, Nora Arnezeder",
                    desc: "Un boxeur déchu découvre une méthode de combat israélienne.",
                    cmd: "demo://vod/9", provider: "prime"),
        CatalogItem(id: "v10", name: "Victorian Psycho", year: 2026, age: "16+", genres: ["Horreur", "Thriller"],
                    badges: ["MULTI"], rating: "6.6", duration: 108,
                    director: "Grace Palmer", cast: "Andrea Riseborough, Tobias Santelmann",
                    desc: "Londres, 1890 : une gouvernante trop parfaite arrive dans une demeure.",
                    cmd: "demo://vod/10", provider: "apple"),
        CatalogItem(id: "v11", name: "Une promesse en hiver", year: 2025, age: "10+", genres: ["Romance", "Drame"],
                    badges: ["VFF"], rating: "6.7", duration: 107,
                    director: "Claire Lejeune", cast: "Juliette Binoche, Guillaume Canet",
                    desc: "Deux anciens amours se retrouvent quinze ans plus tard sous la neige.",
                    cmd: "demo://vod/11", provider: "netflix"),
        CatalogItem(id: "v12", name: "Les Aventuriers du temps", year: 2025, age: "10+", genres: ["Aventure", "Famille"],
                    badges: ["VFF"], rating: "6.3", duration: 116,
                    director: "Jérôme Navarro", cast: "Jérôme Commandeur, Mélanie Laurent",
                    desc: "Une expédition scolaire bascule dans les années 1920.",
                    cmd: "demo://vod/12", provider: "prime"),
        CatalogItem(id: "v13", name: "L'Étoile du désert", year: 2025, age: "12+", genres: ["Aventure", "Drame"],
                    badges: ["MULTI"], rating: "7.1", duration: 124,
                    director: "Nadia Ziani", cast: "Leïla Bekhti, Tahar Rahim",
                    desc: "Une astronome traverse le Sahara pour retrouver une météorite disparue.",
                    cmd: "demo://vod/13", provider: "apple"),
        CatalogItem(id: "v14", name: "Minuit à Paris 13", year: 2024, age: "12+", genres: ["Comédie", "Drame"],
                    badges: ["VFF"], rating: "6.5", duration: 101,
                    director: "Antoine Meyer", cast: "Pierre Niney, Adèle Exarchopoulos",
                    desc: "Une nuit d'errance dans un arrondissement qui n'existe pas.",
                    cmd: "demo://vod/14", provider: "netflix"),
        CatalogItem(id: "v15", name: "Le Dernier Vol", year: 2024, age: "12+", genres: ["Thriller"],
                    badges: ["MULTI"], rating: "6.4", duration: 113,
                    director: "Hélène Caron", cast: "Vincent Cassel, Clotilde Hesme",
                    desc: "Un pilote accepte un colis de trop pour son dernier vol.",
                    cmd: "demo://vod/15", provider: "paramount"),
        CatalogItem(id: "v16", name: "La Rivière rouge", year: 2024, age: "14+", genres: ["Thriller", "Drame"],
                    badges: ["VFF"], rating: "6.2", duration: 119,
                    director: "Théo Marchand", cast: "Romain Duris, Noée Abita",
                    desc: "Une disparition réveille les secrets d'une vallée.",
                    cmd: "demo://vod/16", provider: "prime"),
        CatalogItem(id: "v17", name: "Sous la glace", year: 2024, age: "12+", genres: ["Policier"],
                    badges: ["VOSTFR"], rating: "6.8", duration: 111,
                    director: "Anna Lindqvist", cast: "Sverrir Gudnason, Alba August",
                    desc: "Un corps est retrouvé sous la glace d'un lac norvégien.",
                    cmd: "demo://vod/17", provider: "netflix"),
        CatalogItem(id: "v18", name: "L'Ombre du passé", year: 2023, age: "12+", genres: ["Drame", "Policier"],
                    badges: ["VFF"], rating: "7.0", duration: 125,
                    director: "Éric Valette", cast: "Jean Dujardin, Sandrine Kiberlain",
                    desc: "Un juge d'instruction rouvre une affaire vieille de vingt ans.",
                    cmd: "demo://vod/18", provider: "apple"),
        CatalogItem(id: "v19", name: "Le Château de verre", year: 2023, age: "10+", genres: ["Fantastique", "Famille"],
                    badges: ["MULTI"], rating: "6.4", duration: 105,
                    director: "Lila Dubois", cast: "Isabelle Huppert, Louis de Laâge",
                    desc: "Une botaniste hérite d'une serre où poussent d'étranges cristaux.",
                    cmd: "demo://vod/19", provider: "prime"),
        CatalogItem(id: "v20", name: "Voyage au bout du monde", year: 2023, age: "10+", genres: ["Aventure"],
                    badges: ["VFF"], rating: "6.6", duration: 130,
                    director: "Paul Garrigue", cast: "Reda Kateb, Camille Cottin",
                    desc: "Un géologue et une reporter perdus sur une île volcanique.",
                    cmd: "demo://vod/20", provider: "paramount"),
        CatalogItem(id: "v21", name: "Les Fauves", year: 2022, age: "14+", genres: ["Drame", "Policier"],
                    badges: ["VFF"], rating: "6.5", duration: 102,
                    director: "Karim Dridi", cast: "Raphaël Quenard, Lyna Khoudri",
                    desc: "Chronique d'une brigade de nuit dans une ville qui ne dort jamais.",
                    cmd: "demo://vod/21", provider: "netflix"),
        CatalogItem(id: "v22", name: "Un été brûlant", year: 2022, age: "12+", genres: ["Romance", "Drame"],
                    badges: ["VFF"], rating: "6.1", duration: 96,
                    director: "Clara Morel", cast: "Adèle Haenel, Benjamin Biolay",
                    desc: "Un été de canicule et une rencontre qui change tout.",
                    cmd: "demo://vod/22", provider: "prime"),
        CatalogItem(id: "v23", name: "Le Prix du silence", year: 2022, age: "14+", genres: ["Thriller"],
                    badges: ["MULTI"], rating: "6.3", duration: 117,
                    director: "Marc Donato", cast: "Gilles Lellouche, Mélanie Doutey",
                    desc: "Un journaliste reçoit un document qu'il n'aurait jamais dû lire.",
                    cmd: "demo://vod/23", provider: "apple"),
        CatalogItem(id: "v24", name: "La Route sauvage", year: 2021, age: "12+", genres: ["Road movie", "Drame"],
                    badges: ["VFF"], rating: "6.9", duration: 109,
                    director: "Simon Bérard", cast: "Mathieu Kassovitz, Adèle Haenel",
                    desc: "Deux inconnus partagent un vieux combi jusqu'au grand Nord.",
                    cmd: "demo://vod/24", provider: "netflix"),
        CatalogItem(id: "v25", name: "Les Rois de la glisse", year: 2021, age: "10+", genres: ["Comédie", "Sport"],
                    badges: ["VFF"], rating: "5.8", duration: 92,
                    director: "Nicolas Brossard", cast: "Franck Gastambide, Alice Belaïdi",
                    desc: "Une équipe de snowboarders ratée tente sa dernière compétition.",
                    cmd: "demo://vod/25", provider: "paramount"),
        CatalogItem(id: "v26", name: "Un dimanche à la campagne", year: 2021, age: "10+", genres: ["Drame"],
                    badges: ["VFF"], rating: "6.7", duration: 114,
                    director: "Bertrand Tahar", cast: "Fanny Ardant, Jean-Pierre Léaud",
                    desc: "Une famille se retrouve le temps d'un week-end pour régler ses comptes.",
                    cmd: "demo://vod/26", provider: "prime"),
        CatalogItem(id: "v27", name: "Un baiser au clair de lune", year: 2021, age: "10+", genres: ["Romance"],
                    badges: ["VOSTFR"], rating: "6.0", duration: 98,
                    director: "Mia Hansen", cast: "Garance Marillier, Thomas Hayes",
                    desc: "Deux voisins que tout oppose se donnent rendez-vous chaque soir.",
                    cmd: "demo://vod/27", provider: "apple"),
        CatalogItem(id: "v28", name: "Le Dernier Combat", year: 2021, age: "16+", genres: ["Action", "Science-fiction"],
                    badges: ["MULTI"], rating: "6.2", duration: 137,
                    director: "Alexandre Tissot", cast: "Samuel Le Bihan, Rebecca Marder",
                    desc: "Dans un monde en ruines, un survivant protège la dernière source d'eau.",
                    cmd: "demo://vod/28", provider: "netflix"),
    ]

    // MARK: - Séries

    static let seriesCats: [Genre] = [
        Genre(id: "sn", title: "NOUVEAUTÉS"),
        Genre(id: "netflix", title: "NETFLIX"),
        Genre(id: "prime", title: "PRIME VIDEO"),
        Genre(id: "paramount", title: "PARAMOUNT+"),
        Genre(id: "apple", title: "APPLE TV"),
        Genre(id: "stop2025", title: "TOP SERIES 2025"),
        Genre(id: "stop2024", title: "TOP SERIES 2024"),
    ]

    private static func makeSeries(_ id: String, _ name: String, _ year: Int, _ age: String,
                                   _ genres: [String], _ provider: String,
                                   _ seasonCount: Int, _ epCount: Int) -> CatalogItem {
        var seasons: [Season] = []
        for s in 0..<seasonCount {
            var eps: [Episode] = []
            for e in 0..<epCount {
                eps.append(Episode(id: "\(id)x\(s + 1)e\(e + 1)",
                                   title: "\(name) — S\(s + 1) E\(e + 1)",
                                   duration: 42 + ((s + e) % 15),
                                   cmd: "demo://series/\(id)/\(s + 1)/\(e + 1)"))
            }
            seasons.append(Season(number: s + 1, episodes: eps))
        }
        return CatalogItem(id: id, name: name, year: year, age: age, genres: genres,
                           badges: ["VOSTFR"], rating: nil, duration: nil, poster: nil, fanart: nil,
                           director: "Showrunner : démo",
                           cast: "Distribution principale",
                           desc: "Série de démonstration — \(seasonCount) saisons, \(epCount) épisodes par saison.",
                           cmd: "demo://series/\(id)", seasons: seasons, provider: provider)
    }

    static let seriesItems: [CatalogItem] = [
        makeSeries("s1", "The Chosen", 2026, "10+", ["Drame", "Historique"], "prime", 2, 4),
        makeSeries("s2", "Lupin", 2025, "12+", ["Policier", "Comédie"], "netflix", 3, 6),
        makeSeries("s3", "Mercredi", 2025, "12+", ["Fantastique", "Comédie"], "netflix", 2, 8),
        makeSeries("s4", "Stranger Things", 2024, "12+", ["Science-fiction", "Horreur"], "netflix", 4, 8),
        makeSeries("s5", "Squid Game", 2024, "16+", ["Thriller", "Action"], "netflix", 2, 7),
        makeSeries("s6", "The Last of Us", 2025, "16+", ["Post-apocalyptique", "Drame"], "prime", 2, 7),
        makeSeries("s7", "La Casa de Papel", 2023, "14+", ["Thriller", "Braquage"], "netflix", 5, 8),
        makeSeries("s8", "Dark", 2023, "14+", ["Science-fiction", "Thriller"], "netflix", 3, 8),
        makeSeries("s9", "Peaky Blinders", 2022, "16+", ["Drame", "Policier"], "paramount", 6, 6),
        makeSeries("s10", "Better Call Saul", 2022, "12+", ["Drame", "Policier"], "apple", 6, 10),
        makeSeries("s11", "The Crown", 2023, "12+", ["Historique", "Drame"], "netflix", 6, 10),
        makeSeries("s12", "Arcane", 2024, "12+", ["Animation", "Fantastique"], "netflix", 2, 9),
    ]
}
