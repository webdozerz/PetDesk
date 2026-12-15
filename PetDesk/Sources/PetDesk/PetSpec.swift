import AppKit

/// Describes how a pet looks. Built-in pets live in `PetLibrary.builtIn`;
/// extra pets are loaded from `*.json` files in the user's Pets folder.
struct PetSpec: Codable, Equatable {
    enum EyeStyle: String, Codable { case cat, dot }
    enum EarStyle: String, Codable { case pointy, round, long, none }
    enum TailStyle: String, Codable { case long, puff, stub, bushy, curl, none }
    enum NoseStyle: String, Codable { case small, button, beak, dots, heart, none }
    enum MouthStyle: String, Codable { case cat, wide, smile, grin }
    enum KeyboardStyle: String, Codable { case graphite, wood, pastel, mint, cream, sky }

    var id: String
    var name: String
    /// Colors are hex strings: "#RRGGBB".
    var body: String
    var belly: String
    var inner: String
    var outline: String
    var eyes: EyeStyle
    var iris: String?
    var ears: EarStyle
    var tail: TailStyle

    // Optional looks; older pet files without them still load.
    /// Light patch around the nose and mouth.
    var muzzle: String?
    var whiskers: Bool?
    /// 0 slim face … 1 round, chubby cheeks.
    var cheeks: CGFloat?
    /// Fur tufts sticking out of the cheeks.
    var cheekTufts: Bool?
    /// The right ear folds over halfway (long ears).
    var floppyEar: Bool?
    /// The tail tip bends into a hook (long tail).
    var crookTail: Bool?
    /// 0 wide open … 0.4 sly half-closed eyes at rest.
    var squint: CGFloat?
    /// Thin light edge on the top-right, so dark pets read on dark wallpapers.
    var rim: String?
    var keyboard: KeyboardStyle?

    /// Defaults: a button nose for round ears, a small triangle otherwise.
    var nose: NoseStyle?
    var mouth: MouthStyle?
    /// Muzzle patch size, 1 = default; big values cover the lower face (fox).
    var muzzleSize: CGFloat?
    /// Head width, 1 = default.
    var headWidth: CGFloat?
    /// Eyes sit in bumps on top of the head (frog), with white eyeballs.
    var eyeBumps: Bool?
    /// Color of the ear tips and the tail tip (fox).
    var earTips: String?
    var tailTip: String?
    /// Two dots above the eyes (shiba).
    var brows: String?
    /// Three short stripes on the forehead (tabby).
    var stripes: String?
    /// Feathered wing tips instead of paws with toe beans (goose).
    var wings: Bool?
    /// A long neck: a smaller head raised above the body (goose).
    var neck: Bool?
    /// Cheek color; defaults to pink.
    var blush: String?
    /// A hoodie: body, sleeves and a hood around the chin in this color (frog).
    var hoodie: String?
    /// Hood lining, cuffs and drawstring tips.
    var hoodieTrim: String?
    /// A dark band across the eyes, the raccoon way; the eyes get light rims so they read on it.
    var mask: String?
    /// Dark rings across the tail (bushy tail).
    var tailRings: String?
    /// Puffed cheek pouches in this color, bulging out of the lower head (hamster); they puff up more when happy.
    var pouches: String?
    /// Two little front teeth under the mouth (hamster).
    var teeth: Bool?
    /// Color of the paws ("socks"), when they differ from the body (tuxedo cat).
    var socks: String?
    /// Eye size, 1 = default; bigger eyes also sit a little wider apart.
    var eyeSize: CGFloat?
    /// Kitten ears: a bit smaller, with rounded tips, set a little apart (pointy ears).
    var softEars: Bool?
    /// A collar in this color with a little bell under the chin.
    var collar: String?
    /// A bow tie in this color under the chin (on the neck for a long-necked pet).
    var bowTie: String?
    /// A bow in this color on the head, by the left ear.
    var hairBow: String?
    /// Cat habits: kneads the keyboard when idle, purrs when petted, slow-blinks at a cursor that rests nearby.
    var catHabits: Bool?

    /// Child proportions for the baby and teen stages (bigger head and eyes, shorter tail); on by default.
    var childLook: Bool?
    /// How the baby and the teen differ from the grown-up pet: any fields above, for example
    /// `"stages": {"baby": {"body": "#F2C9A0", "ears": "round", "keyboard": "pastel"}}`.
    /// A stage that is not listed looks like the adult.
    var stages: [String: StageLook]?

    /// The look at a growth stage: the adult spec with that stage's fields on top.
    func look(for stage: PetLife.Stage) -> PetSpec {
        guard stage != .adult, let patch = stages?[stage.key], !patch.fields.isEmpty else { return self }
        let key = "\(id)|\(stage.key)"
        if let cached = Self.looks[key], cached.base == self { return cached.look }
        var look = self
        if let base = try? JSONEncoder().encode(self),
           var object = try? JSONSerialization.jsonObject(with: base) as? [String: Any] {
            for (field, value) in patch.fields where field != "id" && field != "stages" { object[field] = value.any }
            if let data = try? JSONSerialization.data(withJSONObject: object),
               let merged = try? JSONDecoder().decode(PetSpec.self, from: data) {
                look = merged
            }
        }
        Self.looks[key] = (self, look)
        return look
    }

    /// Merged looks, built once per pet and stage (the renderer asks every frame).
    private static var looks: [String: (base: PetSpec, look: PetSpec)] = [:]
}

/// Fields of a growth stage in `pet.json`, kept as plain JSON values and laid over the adult spec.
struct StageLook: Codable, Equatable {
    enum Value: Codable, Equatable {
        case string(String), number(Double), bool(Bool)

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let b = try? c.decode(Bool.self) { self = .bool(b) }
            else if let n = try? c.decode(Double.self) { self = .number(n) }
            else { self = .string(try c.decode(String.self)) }
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.singleValueContainer()
            switch self {
            case .string(let s): try c.encode(s)
            case .number(let n): try c.encode(n)
            case .bool(let b): try c.encode(b)
            }
        }

        var any: Any {
            switch self {
            case .string(let s): s
            case .number(let n): n
            case .bool(let b): b
            }
        }
    }

    var fields: [String: Value]

    init(fields: [String: Value]) { self.fields = fields }

    init(from decoder: Decoder) throws {
        fields = try decoder.singleValueContainer().decode([String: Value].self)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(fields)
    }
}

/// A pet the user can pick: drawn in code from a `PetSpec`, or shown from PNG frames.
struct Pet {
    enum Art { case vector(PetSpec), pixel(PixelSpec), sprite(SpriteSet) }
    /// Kneads, purrs and slow-blinks (`PetSpec.catHabits`).
    var catHabits: Bool {
        if case .vector(let spec) = art { return spec.catHabits == true }
        return false
    }
    let id: String
    let name: String
    let art: Art
}

/// PNG frames of an image pet, 640×688 each (the 160×172 canvas at 4×).
final class SpriteSet {
    static let states = ["idle", "look_left", "look_right", "blink", "typing_left", "typing_right",
                         "password", "sleep", "petted"]
    let frames: [String: NSImage]
    /// Frames of the baby and the teen from the `baby/` and `teen/` subfolders; a stage without them uses these.
    private(set) var stages: [String: SpriteSet] = [:]

    init?(folder: URL, withStages: Bool = true) {
        var frames: [String: NSImage] = [:]
        for state in Self.states {
            if let image = NSImage(contentsOf: folder.appendingPathComponent("\(state).png")) { frames[state] = image }
        }
        guard frames["idle"] != nil else { return nil }
        self.frames = frames
        guard withStages else { return }
        for stage in [PetLife.Stage.baby, .teen] {
            if let set = SpriteSet(folder: folder.appendingPathComponent(stage.key, isDirectory: true), withStages: false) {
                stages[stage.key] = set
            }
        }
    }

    /// Picks the frame for a pose; missing frames fall back to `idle`.
    func frame(for p: Pose) -> NSImage {
        if p.stage != .adult, let set = stages[p.stage.key] { return set.frame(for: Pose(stage: .adult, base: p)) }
        let name: String
        if p.cover > 0.5 { name = "password" }
        else if p.sleep > 0.5 { name = "sleep" }
        else if p.happy > 0.5 { name = "petted" }
        else if p.leftPaw > 0.25 { name = "typing_left" }
        else if p.rightPaw > 0.25 { name = "typing_right" }
        else if p.blink > 0.5 { name = "blink" }
        else if p.look.x < -0.35 { name = "look_left" }
        else if p.look.x > 0.35 { name = "look_right" }
        else { name = "idle" }
        return frames[name] ?? frames["idle"]!
    }
}

enum PetLibrary {
    static let builtIn: [PetSpec] = [
        PetSpec(id: "ugolek", name: String(localized: "Котик Уголёк"),
                body: "#24222B", belly: "#F4F1F6", inner: "#F29BB2", outline: "#100E14",
                eyes: .cat, iris: "#F2D44E", ears: .pointy, tail: .long,
                muzzle: "#F4F1F6", whiskers: true, cheeks: 0.75, cheekTufts: true, floppyEar: nil,
                crookTail: true, squint: 0, rim: "#8C86A8", keyboard: .graphite,
                nose: .heart, blush: "#FF7FA6",
                socks: "#F4F1F6", eyeSize: 1.12, softEars: true, collar: "#E8506A", catHabits: true),
        PetSpec(id: "ponchik", name: String(localized: "Мишка Пончик"),
                body: "#D99A5B", belly: "#F6DDB5", inner: "#EFA0A8", outline: "#6B3E1C",
                eyes: .dot, iris: nil, ears: .round, tail: .stub,
                muzzle: "#F6DDB5", whiskers: false, cheeks: 1, cheekTufts: false, floppyEar: nil,
                crookTail: nil, squint: 0, rim: "#F2C08A", keyboard: .wood,
                socks: "#F6DDB5", eyeSize: 1.15, bowTie: "#E8506A"),
        PetSpec(id: "zefir", name: String(localized: "Зайка Зефир"),
                body: "#FBF6F2", belly: "#FFFFFF", inner: "#F7B2C4", outline: "#8F7F78",
                eyes: .dot, iris: nil, ears: .long, tail: .puff,
                muzzle: "#FFFFFF", whiskers: true, cheeks: 0.6, cheekTufts: false, floppyEar: true,
                crookTail: nil, squint: 0, rim: nil, keyboard: .pastel,
                nose: .heart, eyeSize: 1.15, hairBow: "#F48FB1"),
        PetSpec(id: "ryzhik", name: String(localized: "Лис Рыжик"),
                body: "#F28A3C", belly: "#FFF4E6", inner: "#FFB8A8", outline: "#6E2E12",
                eyes: .dot, iris: nil, ears: .pointy, tail: .bushy,
                muzzle: "#FFF4E6", whiskers: false, cheeks: 0.7, cheekTufts: true, floppyEar: nil,
                crookTail: nil, squint: 0, rim: "#FFC48A", keyboard: .graphite,
                muzzleSize: 1.7, earTips: "#4A2A1E", tailTip: "#FFF4E6",
                eyeSize: 1.12, softEars: true),
        PetSpec(id: "mochi", name: String(localized: "Шиба Мочи"),
                body: "#E9A55A", belly: "#FFF1DC", inner: "#F7B2A8", outline: "#6B3A16",
                eyes: .dot, iris: nil, ears: .pointy, tail: .curl,
                muzzle: "#FFF1DC", whiskers: false, cheeks: 0.9, cheekTufts: false, floppyEar: nil,
                crookTail: nil, squint: 0, rim: "#FFD199", keyboard: .cream,
                nose: .button, muzzleSize: 1.45, brows: "#FFF1DC",
                eyeSize: 1.12, softEars: true, collar: "#4AA3DF"),
        PetSpec(id: "kvaka", name: String(localized: "Лягушонок Квака"),
                body: "#9CC47A", belly: "#F3ECC4", inner: "#C4E2A2", outline: "#3F3524",
                eyes: .dot, iris: "#2E211B", ears: .none, tail: .none,
                muzzle: nil, whiskers: false, cheeks: 0.5, cheekTufts: false, floppyEar: nil,
                crookTail: nil, squint: 0, rim: "#D2E8B4", keyboard: .mint,
                nose: PetSpec.NoseStyle.none, mouth: .grin, headWidth: 1.2, eyeBumps: true,
                blush: "#FFCF4F", hoodie: "#FFE27A", hoodieTrim: "#F4A85C"),
        PetSpec(id: "gosha", name: String(localized: "Гусь Гоша"),
                body: "#FBFAF7", belly: "#FFFFFF", inner: "#E8E4DC", outline: "#5A5650",
                eyes: .dot, iris: nil, ears: .none, tail: .puff,
                muzzle: nil, whiskers: false, cheeks: 0.3, cheekTufts: false, floppyEar: nil,
                crookTail: nil, squint: 0, rim: nil, keyboard: .sky,
                nose: .beak, headWidth: 0.92, wings: true, neck: true,
                eyeSize: 1.15, bowTie: "#5DA9FF"),
        PetSpec(id: "tosha", name: String(localized: "Енотик Тоша"),
                body: "#9A97A3", belly: "#E9E6EE", inner: "#D9A7B4", outline: "#3A3640",
                eyes: .dot, iris: nil, ears: .pointy, tail: .bushy,
                muzzle: "#F7F5FA", whiskers: true, cheeks: 0.8, cheekTufts: true, floppyEar: nil,
                crookTail: nil, squint: 0, rim: "#D6D3E0", keyboard: .sky,
                nose: .button, muzzleSize: 1.35, earTips: "#F2F0F6", tailTip: "#3E3A46",
                brows: "#F7F5FA", mask: "#3E3A46", tailRings: "#4A4652",
                eyeSize: 1.08, softEars: true),
        PetSpec(id: "oreshek", name: String(localized: "Хомячок Орешек"),
                body: "#F2B266", belly: "#FFF7EA", inner: "#F7A9B6", outline: "#6E3F1E",
                eyes: .dot, iris: nil, ears: .round, tail: .none,
                muzzle: "#FFF7EA", whiskers: true, cheeks: 1, cheekTufts: false, floppyEar: nil,
                crookTail: nil, squint: 0, rim: "#FFD39C", keyboard: .cream,
                nose: .heart, muzzleSize: 1.2, pouches: "#FFF7EA", teeth: true,
                eyeSize: 1.18),
    ]

    /// Pixel pets are only loaded from the user's folder for now.
    static let pixel: [PixelSpec] = []

    /// Folder for user-made pets (inside the sandbox container when sandboxed).
    static var userFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("PetDesk/Pets", isDirectory: true)
    }

    /// Built-in drawn pets, then image pets shipped in the app, then the user's own pets.
    static func loadAll() -> [Pet] {
        var pets = builtIn.map { Pet(id: $0.id, name: $0.name, art: .vector($0)) }
            + pixel.map { Pet(id: $0.id, name: $0.name, art: .pixel($0)) }
        func add(_ pet: Pet) { if !pets.contains(where: { $0.id == pet.id }) { pets.append(pet) } }

        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("Pets", isDirectory: true) {
            for folder in contents(of: bundled) { if let pet = spritePet(in: folder) { add(pet) } }
        }

        let folder = userFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for item in contents(of: folder) {
            if item.pathExtension == "json",
               let data = try? Data(contentsOf: item),
               let spec = try? JSONDecoder().decode(PetSpec.self, from: data) {
                add(Pet(id: spec.id, name: spec.name, art: .vector(spec)))
            } else if item.pathExtension == "json",
                      let data = try? Data(contentsOf: item),
                      let spec = try? JSONDecoder().decode(PixelSpec.self, from: data) {
                add(Pet(id: spec.id, name: spec.name, art: .pixel(spec)))
            } else if let pet = spritePet(in: item) {
                add(pet)
            }
        }
        return pets
    }

    /// A folder with `pet.json` ({"id", "name"}) and PNG frames named after `SpriteSet.states`.
    private static func spritePet(in folder: URL) -> Pet? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("pet.json")),
              let info = try? JSONDecoder().decode([String: String].self, from: data),
              let id = info["id"], let name = info["name"],
              let sprites = SpriteSet(folder: folder) else { return nil }
        return Pet(id: id, name: name, art: .sprite(sprites))
    }

    private static func contents(of folder: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Writes an example file so people can see the format.
    static func writeExampleIfNeeded() {
        let url = userFolder.appendingPathComponent("example.json.txt")
        // The template is ours: rewrite an older one that predates growth stages.
        if let old = try? String(contentsOf: url, encoding: .utf8), old.contains("\"stages\"") { return }
        var example = builtIn[0]
        example.id = "my-pet"
        example.name = String(localized: "Мой питомец")
        example.body = "#6B8FD6"
        example.stages = [
            "baby": StageLook(fields: ["body": .string("#9DB8EE"), "ears": .string("round"), "keyboard": .string("pastel")]),
            "teen": StageLook(fields: ["body": .string("#84A4E2")]),
        ]
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(example) else { return }
        try? data.write(to: url)
    }
}

extension NSColor {
    convenience init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(srgbRed: CGFloat((v >> 16) & 0xFF) / 255,
                  green: CGFloat((v >> 8) & 0xFF) / 255,
                  blue: CGFloat(v & 0xFF) / 255,
                  alpha: 1)
    }
}
