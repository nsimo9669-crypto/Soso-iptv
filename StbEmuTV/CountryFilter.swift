import Foundation

/// Filtre « pays » : ne garde que les bouquets du monde arabe et français.
///
/// 2.51 : toute la décision se prend sur des **mots entiers**. L'ancienne
/// version cherchait « fr » ou « ar » à l'intérieur des mots : « AFRICA »
/// contenait « fr », « U.S.A » contenait « sa ». Désormais :
///   1. normalisation (minuscules, sans accents, « U.S.A » → « usa »,
///      tout caractère non alphanumérique → espace) ;
///   2. découpage en mots entiers ;
///   3. exclusion PRIORITAIRE (même si un mot arabe/français est présent) ;
///   4. inclusion si un mot entier appartient à la liste des mots gardés ;
///   5. sinon : catégorie « non reconnue » (masquée, mais listée au diag).
///
/// Les deux listes sont ici et nulle part ailleurs.
enum CountryFilter {

    // MARK: Les deux listes

    /// 1b : exclusion prioritaire. Un seul de ces mots entiers suffit à
    /// écarter la catégorie, même si elle contient aussi « fr » ou « ar ».
    static let excludeWords: Set<String> = [
        "africa", "afrique", "usa", "us", "uk", "canada", "quebec", "espana",
        "spain", "italia", "germany", "turkish", "turk", "portugal", "latino",
        "romania", "scandinavia", "international", "dom", "tom", "yougoslavia",
        // Compléments mesurés sur le portail (continents et pays voisins).
        "asia", "asie", "australia", "australie", "austria", "autriche",
        "sweden", "suede", "belgium", "belgique", "luxembourg", "suisse",
        "switzerland", "netherlands", "hollande", "poland", "pologne",
        "russia", "russie", "ukraine", "albania", "albanie", "greece", "grece",
        "bulgaria", "bulgarie", "serbia", "serbie", "croatia", "croatie",
        "bosnia", "bosnie", "macedonia", "slovenia", "slovaquie", "hongrie",
        "hungary", "roumanie", "moldova", "baltics", "balkan", "balkans",
        "adria", "caucasus", "israel", "iran", "india", "pakistan", "china",
        "japan", "korea", "vietnam", "thailand", "indonesia", "malaysia",
        "philippines", "mexico", "mexique", "argentina", "colombia", "chile",
        "peru", "venezuela", "ecuador", "bolivia", "paraguay", "uruguay",
        "cuba", "brasil", "brazil", "bresil", "nigeria", "ghana", "kenya",
        "ethiopia", "senegal", "cameroun", "congo", "madagascar", "mali",
        "guinee", "niger", "tchad", "gabon", "burundi", "rwanda", "haiti",
        "oceanie", "oceania", "pacific", "pacifique", "exyu", "yugoslavia",
        // Compléments GenTeam : noms natifs, ligues et PPV étrangers.
        "deutschland", "deutsch", "italiano", "nederland", "polska", "sverige",
        "norge", "danmark", "suomi", "magyar", "slovensko", "hrvatska",
        "srbija", "bosna", "makedonija", "turkiye", "brasil", "espagnol",
        "ppv", "laliga", "premier", "premiership", "championship", "epl",
        "bundesliga", "eredivisie", "nfl", "nba", "mlb", "nhl", "ufc", "wwe",
        "gaa", "gaahq",
        // Pays étrangers en arabe (formes normalisées).
        "بلغاريا", "فلبين", "ماليزيا", "كولومبيا", "لاتينيه", "لاتيني",
        "اسبانيا", "ايطاليا", "مانيا", "بريطانيا", "انجلترا", "امريكا", "كندا",
        "مكسيك", "برازيل", "ارجنتين", "تشيلي", "بيرو", "فنزويلا", "برتغال",
        "بولندا", "اوكرانيا", "روسيا", "تركيا", "يونان", "رومانيا", "البانيا",
        "النمسا", "بلجيكا", "هولندا", "السويد", "النرويج", "الدنمارك", "فنلندا",
        "سويسرا", "المجر", "التشيك", "سلوفاكيا", "سلوفينيا", "كرواتيا", "صربيا",
        "البوسنه", "مقدونيا", "قبرص", "الهند", "باكستان", "بنغلاديش", "اندونيسيا",
        "تايلاند", "فيتنام", "الصين", "اليابان", "كوريا", "استراليا", "نيوزيلندا",
        "نيجيريا", "غانا", "كينيا", "افريقيا", "اسيا", "اوروبا", "اوربا",
        "اسرائيل", "ايران"
    ]

    /// 1c : inclusion. La catégorie est gardée si **au moins un** mot entier
    /// est présent dans cette liste.
    static let includeWords: Set<String> = [
        "fr", "france", "francais", "ar", "arab", "arabe", "arabes", "arabic",
        "arabia", "ksa", "saudi", "maghreb", "dz", "algerie", "ma", "maroc",
        "tn", "tunisie", "eg", "egypt", "egypte", "ae", "uae", "emirates",
        "qa", "qatar", "kw", "kuwait", "bh", "bahrain", "om", "oman", "iq",
        "iraq", "jo", "jordan", "lb", "lebanon", "sy", "syria", "ly", "libya",
        "sd", "sudan", "ye", "yemen", "mr", "mauritanie", "ps", "palestine",
        "shahid", "osn", "mbc", "alwan",
        // Mots de bouquets arabes fréquents sur ce portail (mesurés).
        "beinsport", "bein", "rotana", "jazeera", "arabiya", "alkass", "ssc",
        "lbc", "otv", "nessma", "elhiwar", "echorouk", "ennahar", "watania",
        "samira", "tamazight", "aflam", "canal", "canalplus", "tf1", "m6",
        "rmc", "bfm", "cnews", "lci", "arte", "tmc", "w9", "cstar", "gulli",
        "tv5", "francetv", "ushuaia", "paris", "comedy", "serieclub",
        // Compléments GenTeam : thèmes français et monde arabe en arabe.
        "information", "informations", "info", "actualite", "actualites",
        "documentaire", "documentaires", "culture", "decouverte", "decouvertes",
        "sport", "sports", "sportif", "sportive", "foot", "cinema", "film",
        "films", "serie", "series", "drame", "enfants", "enfant", "jeunesse",
        "dessin", "anime", "musique", "divertissement", "cuisine", "voyage",
        "religion", "histoire", "science", "sciences", "general", "generale", "generaliste", "divertissement",
        // France / monde arabe en arabe (formes normalisées, avec ou sans ال).
        "فرنسا", "فرنسي", "فرنسيه", "عرب", "عربي", "عربيه", "عربية",
        "المغرب", "مغرب", "مغربي", "المغربيه", "الجزائر", "جزائر", "جزائري",
        "تونس", "تونسي", "تونسيه", "ليبيا", "ليبيه", "مصر", "مصري", "مصريه",
        "السودان", "سودان", "سوداني", "موريتانيا", "الصومال", "جيبوتي",
        "السعوديه", "السعودية", "سعودي", "سعوديه", "الامارات", "امارات",
        "اماراتي", "دبي", "ابوظبي", "قطر", "الكويت", "كويت", "البحرين", "بحرين",
        "عمان", "اليمن", "يمن", "يمني", "الاردن", "اردن", "اردني", "لبنان",
        "لبناني", "سوريا", "سوري", "العراق", "عراق", "عراقي", "فلسطين",
        "فلسطيني", "فلسطينيه", "الخليج", "خليج", "خليجي",
        // Thèmes en arabe.
        "اخبار", "اخباري", "وثائقي", "وثائقيات", "رياضه", "رياضي", "افلام",
        "فيلم", "مسلسلات", "مسلسل", "دراما", "اطفال", "كرتون", "موسيقي",
        "موسيقا", "ترفيه", "طبخ", "سفر", "منوعات", "اسلام", "قران"
    ]

    /// 1d : toujours gardés, quel que soit le reste.
    static let neutralWords: Set<String> = [
        "tout", "toutes", "tous", "all", "favoris", "favorites", "favori",
        "fav", "accueil", "home"
    ]

    // MARK: Réglage

    /// Choix mémorisé, actif par défaut.
    static var isEnabled: Bool {
        get {
            if UserDefaults.standard.object(forKey: "countryFilterOn") == nil { return true }
            return UserDefaults.standard.bool(forKey: "countryFilterOn")
        }
        set { UserDefaults.standard.set(newValue, forKey: "countryFilterOn") }
    }

    // MARK: Normalisation

    /// Minuscules, sans accents, points des sigles supprimés, puis tout
    /// caractère non alphanumérique remplacé par une espace.
    static func normalize(_ text: String) -> String {
        var t = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
        // « U.S.A » → « USA » : on retire le point entre deux lettres isolées.
        t = t.replacingOccurrences(of: "([a-z])\\.(?=[a-z])", with: "$1", options: .regularExpression)
        // Arabe : diacritiques, tatweel et variantes de lettres néttoyés.
        for c in ["\u{0640}", "\u{064B}", "\u{064C}", "\u{064D}", "\u{064E}", "\u{064F}", "\u{0650}", "\u{0651}", "\u{0652}", "\u{0670}"] {
            t = t.replacingOccurrences(of: c, with: "")
        }
        for (a, b) in [("أ", "ا"), ("إ", "ا"), ("آ", "ا"), ("ى", "ي"), ("ئ", "ي"), ("ؤ", "و"), ("ة", "ه")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        let autorises = CharacterSet.alphanumerics
        var sortie = ""
        for scalaire in t.unicodeScalars {
            sortie.append(autorises.contains(scalaire) ? Character(scalaire) : " ")
        }
        return sortie
    }

    /// Mots entiers d'un nom de catégorie.
    static func words(_ text: String) -> [String] {
        let bruts = normalize(text).split(whereSeparator: { $0 == " " }).map(String.init).filter { !$0.isEmpty }
        var out = bruts
        for mot in bruts where mot.hasPrefix("ال") && mot.count > 3 {
            let sansAl = String(mot.dropFirst(2))
            if !out.contains(sansAl) { out.append(sansAl) }
        }
        return out
    }

    // MARK: Décision

    enum Decision: Equatable {
        case garde(String)      // mot qui a déclenché la garde
        case ecarte(String)     // mot qui a déclenché l'exclusion
        case inconnu            // aucun mot reconnu
    }

    /// 2.51 : memoisation. Le direct compte 12 196 chaines : sans cache, la
    /// normalisation regex etait refaite pour chaque chaine (≈ 10 s avant
    /// d'afficher les categories).
    private static var memo: [String: Decision] = [:]
    private static let verrou = NSLock()

    static func verdict(_ category: String) -> Decision {
        verrou.lock()
        if let connu = memo[category] { verrou.unlock(); return connu }
        verrou.unlock()
        let decision = calculer(category)
        verrou.lock()
        memo[category] = decision
        verrou.unlock()
        return decision
    }

    private static func calculer(_ category: String) -> Decision {
        let mots = words(category)
        guard !mots.isEmpty else { return .inconnu }
        if mots.contains(where: { neutralWords.contains($0) }) { return .garde("tout/favoris") }
        // 1b : l'exclusion passe AVANT l'inclusion.
        if let mot = mots.first(where: { excludeWords.contains($0) }) { return .ecarte(mot) }
        if let mot = mots.first(where: { includeWords.contains($0) }) { return .garde(mot) }
        return .inconnu
    }

    /// Vrai si la catégorie doit être affichée.
    static func keep(category: String) -> Bool {
        guard isEnabled else { return true }
        switch verdict(category) {
        case .garde: return true
        case .ecarte: return false
        case .inconnu: return false   // 1d : masquée, mais listée au diag
        }
    }

    // MARK: Rapport pour le diagnostic

    static func report(_ categories: [String]) -> String {
        var gardees: [(String, String)] = []
        var ecartees: [(String, String)] = []
        var inconnues: [String] = []
        var vues = Set<String>()
        for nom in categories where !vues.contains(nom) {
            vues.insert(nom)
            switch verdict(nom) {
            case .garde(let mot): gardees.append((nom, mot))
            case .ecarte(let mot): ecartees.append((nom, mot))
            case .inconnu: inconnues.append(nom)
            }
        }
        func tete(_ liste: [(String, String)]) -> String {
            liste.prefix(10).map { "\($0.0) [\($0.1)]" }.joined(separator: ", ")
        }
        return "filtre pays : \(isEnabled ? "actif" : "inactif") · \(gardees.count) gardees (\(tete(gardees))) · \(ecartees.count) ecartees (\(tete(ecartees))) · \(inconnues.count) non reconnues (\(inconnues.prefix(10).joined(separator: ", ")))"
    }
}
