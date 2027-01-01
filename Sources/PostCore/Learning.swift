import Foundation

// The local catalog is the fixed 2026-12-26 curriculum. It contains no
// attendance, scores, deadlines or inferred course completions.
enum LearningPlan {
    static let start = "2026-12-27"
    static let end = "2027-06-30"
    enum Skill: String {
        case understanding = "理解", reading = "読解", implementation = "実装", judgment = "技術的判断力"
    }
    struct Unit: Identifiable, Equatable {
        let id: String
        let chapter: Int
        let title: String
        let minutes: Int
        let skills: [Skill]
        var required: Bool { id.hasPrefix("U") }
        var taskTitle: String { id + " " + title }
        var action: String { taskTitle + (id == firstUnit ? "（第1回）" : "") }
        var skillNames: String { skills.map(\.rawValue).joined(separator: "・") }

        func draft() -> LearningEntry {
            var entry = LearningEntry()
            entry.selectUnit(id)
            return entry
        }
    }

    static let units: [Unit] = [
        .init(id: "U01", chapter: 1, title: "誰が型を調べ、誰が実行するか", minutes: 60, skills: [.understanding, .reading]),
        .init(id: "U02", chapter: 1, title: "開発環境から実行結果まで", minutes: 90, skills: [.understanding, .reading]),
        .init(id: "U03", chapter: 1, title: "変数・値・型の推論", minutes: 90, skills: [.understanding, .reading, .implementation]),
        .init(id: "U04", chapter: 1, title: "式・演算子・文字列からの変換", minutes: 120, skills: [.understanding, .reading, .implementation]),
        .init(id: "U05", chapter: 2, title: "条件と境界", minutes: 90, skills: [.understanding, .reading, .implementation]),
        .init(id: "U06", chapter: 2, title: "関数を呼び、結果を使う", minutes: 150, skills: [.understanding, .reading, .implementation]),
        .init(id: "U07", chapter: 2, title: "反復と配列の入口", minutes: 120, skills: [.reading, .implementation]),
        .init(id: "U08", chapter: 3, title: "スコープとクロージャ", minutes: 120, skills: [.understanding, .reading]),
        .init(id: "U09", chapter: 3, title: "オブジェクトと型定義", minutes: 120, skills: [.understanding, .reading, .implementation]),
        .init(id: "U10", chapter: 3, title: "共有・コピー・意図しない変更", minutes: 120, skills: [.reading, .implementation, .judgment]),
        .init(id: "U11", chapter: 4, title: "ユニオン型と絞り込み", minutes: 120, skills: [.understanding, .reading, .implementation]),
        .init(id: "U12", chapter: 4, title: "検索・抽出・変換と資料の引き方", minutes: 150, skills: [.reading, .implementation, .judgment]),
        .init(id: "U13", chapter: 4, title: "状態を型で表す", minutes: 90, skills: [.understanding, .reading, .judgment]),
        .init(id: "U14", chapter: 5, title: "モジュールと依存関係", minutes: 90, skills: [.understanding, .reading, .implementation]),
        .init(id: "U15", chapter: 5, title: "例外処理とデバッグ", minutes: 120, skills: [.understanding, .reading, .implementation]),
        .init(id: "U16", chapter: 5, title: "中間総合演習　テストから設計を見直す", minutes: 150, skills: [.reading, .implementation, .judgment]),
        .init(id: "U17", chapter: 6, title: "ジェネリクスで入出力を結ぶ", minutes: 90, skills: [.understanding, .reading]),
        .init(id: "U18", chapter: 6, title: "クラス・this・オブジェクト指向の入口", minutes: 120, skills: [.understanding, .reading, .judgment]),
        .init(id: "U19", chapter: 6, title: "JSONと外から来た値の検証", minutes: 150, skills: [.understanding, .implementation, .judgment]),
        .init(id: "U20", chapter: 7, title: "HTMLとDOMの対応", minutes: 120, skills: [.understanding, .reading, .implementation]),
        .init(id: "U21", chapter: 7, title: "イベントと状態の変化", minutes: 120, skills: [.reading, .implementation]),
        .init(id: "U22", chapter: 7, title: "保存と復元の小演習", minutes: 120, skills: [.implementation, .judgment]),
        .init(id: "U23", chapter: 8, title: "非同期処理とPromise", minutes: 90, skills: [.understanding, .reading]),
        .init(id: "U24", chapter: 8, title: "async/await と失敗の伝わり方", minutes: 90, skills: [.understanding, .implementation]),
        .init(id: "U25", chapter: 8, title: "HTTPとAPI通信の総合演習", minutes: 180, skills: [.reading, .implementation, .judgment]),
        .init(id: "U26", chapter: 9, title: "Node.jsで動く処理と依存先", minutes: 120, skills: [.understanding, .reading]),
        .init(id: "U27", chapter: 9, title: "サーバー側で要求を処理する", minutes: 120, skills: [.understanding, .implementation, .judgment]),
        .init(id: "U28", chapter: 9, title: "初見のAPIを一次資料から習得する", minutes: 120, skills: [.understanding, .reading, .implementation, .judgment]),
        .init(id: "U29", chapter: 10, title: "総合演習Ⅰ　小機能を設計して実証する", minutes: 210, skills: [.understanding, .implementation, .judgment]),
        .init(id: "U30", chapter: 10, title: "総合演習Ⅱ　AIの設計と実装を査読する", minutes: 150, skills: [.understanding, .reading, .implementation, .judgment]),
        .init(id: "E01", chapter: 4, title: "Map・Setと配列の選択", minutes: 90, skills: [.implementation, .judgment]),
        .init(id: "E02", chapter: 6, title: "ジェネリック関数を設計する", minutes: 120, skills: [.implementation, .judgment]),
        .init(id: "E03", chapter: 6, title: "クラス設計と継承・合成", minutes: 120, skills: [.reading, .implementation, .judgment]),
        .init(id: "E04", chapter: 8, title: "複数の非同期処理を組み合わせる", minutes: 150, skills: [.understanding, .implementation, .judgment]),
    ]
    static let required = units.filter(\.required).count
    static let advanced = units.count - required
    static let firstUnit = units[0].id
    static let firstTheme = units[0].title
    static func unit(_ id: String) -> Unit? {
        units.first { $0.id == id }
    }

    static let chapters = [
        "JSの実行とTSの型検査",
        "条件・関数・反復",
        "関数とデータの持ち方",
        "データの選択と型の絞り込み",
        "分割・デバッグ・テスト",
        "型と実行時のデータ",
        "ブラウザーの画面・操作・保存",
        "非同期処理とHTTP通信",
        "サーバーの役割と技術資料の活用",
        "総合演習とAIの提案の検証",
    ]
    static let materials = ["JS Primer", "TS Handbook", "MDN"]

    enum Phase: String {
        case before = "開始前", first = "第1週", rest = "休養", second = "第2週", regular = "通常週", after = "計画期間後"
    }
    static func phase(on day: String) -> Phase {
        if day < start { return .before }
        if day <= "2027-01-03" { return .first }
        if day <= "2027-01-10" { return .rest }
        if day <= "2027-01-17" { return .second }
        return day <= end ? .regular : .after
    }
}

// One local, user-confirmed snapshot. Neither an entry's UUID nor its position
// in the history represents a curriculum ID, a study date, or an achievement.
struct LearningEntry: Identifiable, Codable, Equatable {
    enum State: String, CaseIterable, Codable {
        case notStarted = "未履修", learning = "学習中", independent = "自力到達", retained = "定着確認済み", review = "要復習"
    }
    enum Attendance: String, CaseIterable, Codable {
        case unknown = "未確認", notStarted = "未履修", attended = "履修済み"
    }
    enum Review: String, CaseIterable, Codable {
        case unknown = "未確認", planned = "予定", done = "復習済み"
    }
    enum Level: String, CaseIterable, Codable {
        case unknown = "未確認", notDone = "未実施", hinted = "ヒントあり", independent = "自力", ai = "AIが担当"
        case assisted = "支援あり", reference = "解答参照", untested = "動作未確認"
    }
    enum Result: String, CaseIterable, Codable {
        case correct = "○", partial = "△", incorrect = "×"
    }
    struct Evidence: Codable, Equatable {
        // Keep the original raw value readable by earlier versions. Store
        // the more precise support classification separately when needed.
        private var baseLevel: Level = .unknown
        private var support: Level?
        // A remote confirmation belongs only to that exact assessment. Editing
        // the score or level cannot reuse an old local note as fresh evidence.
        private var syncedPersonal: Bool?
        fileprivate mutating func invalidateConfirmation() {
            if syncedPersonal != nil { syncedPersonal = false }
        }
        var note: String {
            didSet { if note != oldValue { syncedPersonal = nil } }
        }
        enum CodingKeys: String, CodingKey { case baseLevel = "level", support, note, result, syncedPersonal }
        var level: Level {
            get { support ?? baseLevel }
            set {
                if newValue != level { invalidateConfirmation() }
                switch newValue {
                case .assisted, .reference: baseLevel = .hinted; support = newValue
                case .untested: baseLevel = .unknown; support = newValue
                default: baseLevel = newValue; support = nil
                }
            }
        }
        init(level: Level = .unknown, note: String = "", result: Result? = nil) {
            self.note = note
            self.result = result
            self.level = level
        }

        // Previous records have no explicit score. Do not infer a mark.
        var result: Result? {
            didSet { if result != oldValue { invalidateConfirmation() } }
        }

        mutating func receive(level: Level, result: Result?, personal: Bool) {
            guard self.level != level || self.result != result || self.personal != personal else { return }
            self.level = level
            self.result = result
            syncedPersonal = personal
        }
        var passed: Bool { result == .correct && personal }

        // Use the same disqualifiers for direct edits and report drafts.
        // Authorised reading material alone is not an answer key.
        static func qualification(in text: String) -> Level? {
            let words = text.filter { !$0.isWhitespace && !$0.isPunctuation }
            if ["未実行","未検証","動作未確認","実行未確認","実行はまだ","実行していない","実行してない",
                "動かしていない","動作確認していない","動作確認はまだ"].contains(where: words.contains) { return .untested }
            if words.range(of: #"(?:解答|答え|解法|正解例|完成コード)(?:を|の)?(?:参照|見(?:て|た|な[が]|まし)|閲覧|写|参考|読ん)(?!せず|しな|なし|無し|していな)"#, options: .regularExpression) != nil {
                return .reference
            }
            if ["支援あり","支援有り","支援を受け","助言を受け","手伝ってもら"].contains(where: words.contains) {
                return .assisted
            }
            if ["ヒントをもら","ヒントを受け","ヒントあり","ヒント有り","ヒント付き","ヒントで","ヒントを参考"].contains(where: words.contains) {
                return .hinted
            }
            return nil
        }

        // Credit requires an explicit choice plus the learner's concrete work.
        // A contradictory attribution or a bare test result needs another review.
        var personal: Bool {
            guard level == .independent else { return false }
            if let syncedPersonal { return syncedPersonal }
            guard Self.qualification(in: note) == nil else { return false }
            let text = note.lowercased().filter { !$0.isWhitespace && !$0.isPunctuation }
            guard text.contains(where: \.isLetter) else { return false }
            let conflicts = [
                #"(codex|ai)(が|は|で|による|に|の|生成|作成|実装|担当|出力)|自動生成|生成コード"#,
                #"未確認|未実施|未実装|していない|できなかった|する予定"#,
                #"^(自動)?(テスト)?(は|が)?[0-9０-９]*件?(は|が)?(合格|通った|成功|パス)(した)?$"#,
                #"^(私[はが]|自力で?|自分で|独力で?|本人が)*(実装|説明|理解|読解|判断|回答|確認|演習|復習)?(できた|した|わかった|分かった|書いた|完了|済み?)?$"#
            ]
            return !conflicts.contains { text.range(of: $0, options: .regularExpression) != nil }
        }
    }

    // Keep deleted snapshots in append order. Existing reports still point to
    // the same IDs and even a deleted rename can connect two active revisions.
    var deletedAt: Date?
    var editStamp: UUID?
    enum Field: String, Codable {
        case attendance, state, review, studiedDay, reviewDay, attainedDay
        case understanding, reading, implementation, judgment, retention, next, practice, material
    }
    var inherited: Set<Field>?
    var id = UUID()
    var revises: UUID?
    var theme = ""
    var unitID = "" {
        didSet {
            guard oldValue != unitID else { return }
            understanding.invalidateConfirmation()
            reading.invalidateConfirmation()
            implementation.invalidateConfirmation()
            judgment.invalidateConfirmation()
            retention.invalidateConfirmation()
        }
    }
    var chapter: Int?
    var material = ""
    var practice = ""
    var next = ""
    var state: State?
    var attendance: Attendance = .unknown
    var review: Review = .unknown
    var understanding = Evidence()
    var reading = Evidence()
    var implementation = Evidence()
    var judgment = Evidence()
    var retention = Evidence()
    var studiedDay = ""
    var reviewDay = ""
    var attainedDay: String?

    var unit: LearningPlan.Unit? { LearningPlan.unit(unitID) }

    mutating func selectUnit(_ id: String) {
        let replace = ProjectOverview.key(theme).isEmpty || theme == unit?.title
        unitID = id
        if let unit {
            chapter = unit.chapter
            if replace { theme = unit.title }
        }
    }

    // A unit label or material selection alone is not evidence of study.
    var unstartedFirstLesson: Bool {
        guard unitID == LearningPlan.firstUnit, state == nil || state == .notStarted,
              attendance != .attended, review == .unknown,
              studiedDay.isEmpty, reviewDay.isEmpty, (attainedDay ?? "").isEmpty,
              next.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return false }
        let observations: [Evidence] = [understanding,reading,implementation,judgment,retention]
        return observations.allSatisfy {
            ($0.level == .unknown || $0.level == .notDone) && $0.result == nil
        }
    }

    var meetsRequirements: Bool {
        guard let unit else {
            return [understanding, reading, implementation, judgment].contains(where: \.personal)
        }
        return unit.skills.allSatisfy { skill in
            switch skill {
            case .understanding: return understanding.passed
            case .reading: return reading.passed
            case .implementation: return implementation.passed
            case .judgment: return judgment.passed
            }
        }
    }


    // The editor uses one field for the planned or observed day. Reusing a
    // planned date on completion would implicitly confirm a date of study.
    mutating func selectReview(_ selected: Review) {
        if review != selected && (review == .planned || selected == .planned) {
            reviewDay = ""
        }
        review = selected
    }

    enum Issue: String, LocalizedError {
        case theme = "学習テーマを入力してください。"
        case unit = "単元IDと章の組み合わせを確認してください。必修はU01〜U30、発展はE01〜E04です。"
        case date = "日付は年4桁・月2桁・日2桁をハイフンで区切ってください。実施済みの日付に未来は指定できません。"
        case evidence = "本人の具体的な根拠と支援状況を確認してください。支援あり・解答参照・動作未確認は自力での達成に含めません。"
        case state = "学習状態と履修の記録が一致していません。"
        case attainment = "自力到達には自力の根拠が必要です。単元を指定した場合は必須能力すべてに「○」と「自力」を記録してください。"
        case later = "定着の確認には学習日、後日の復習日、復習済みの選択、後日に自力でできた内容が必要です。"
        var errorDescription: String? { rawValue }
    }

    func validate() throws {
        guard !ProjectOverview.key(theme).isEmpty else { throw Issue.theme }
        guard chapter.map({ (1...LearningPlan.chapters.count).contains($0) }) ?? true,
              unitID.isEmpty || (unit != nil && (chapter == nil || chapter == unit?.chapter)) else {
            throw Issue.unit
        }
        if let unit, let known = LearningPlan.units.first(where: { $0.title == theme.trimmingCharacters(in: .whitespacesAndNewlines) }),
           known.id != unit.id { throw Issue.unit }
        let attained = attainedDay ?? ""
        if !studiedDay.isEmpty || !reviewDay.isEmpty || !attained.isEmpty {
            let format = TaskDraft.format("yyyy-MM-dd")
            let today = format.string(from: Date())
            for date in [studiedDay, attained, reviewDay] where !date.isEmpty {
                guard let parsed = format.date(from: date), format.string(from: parsed) == date else { throw Issue.date }
            }
            guard studiedDay <= today, attained <= today, review == .planned || reviewDay <= today else { throw Issue.date }
            if !attained.isEmpty && attained < studiedDay { throw Issue.date }
            if !reviewDay.isEmpty && reviewDay < studiedDay { throw Issue.date }
        }
        guard !(state == .notStarted && attendance == .attended) else { throw Issue.state }
        let skills = [understanding, reading, implementation, judgment]
        guard !(skills + [retention]).contains(where: {
            ($0.level == .independent && !$0.personal) || ($0.level == .untested && $0.result != nil)
        }) else {
            throw Issue.evidence
        }
        if state == .independent || state == .retained {
            guard meetsRequirements else { throw Issue.attainment }
        }
        if state == .retained || retention.level == .independent {
            guard !studiedDay.isEmpty, reviewDay > max(studiedDay, attained), review == .done,
                  retention.personal, unit == nil || retention.passed else { throw Issue.later }
        }
    }

    func revision() -> Self {
        var copy = self
        copy.id = UUID()
        copy.revises = id
        copy.inherited = nil
        return copy
    }

    // Build 33 copied all evidence into each follow-up. An unchanged field
    // belongs to its source, not to the report that merely added a next step.
    // Freeze this distinction before correcting a source for the first time.
    func resolving(original: Self, current: Self, overriding previous: Self? = nil) -> Self {
        var result = self
        var fields = Set<Field>()
        func field<T: Equatable>(_ name: Field, _ path: WritableKeyPath<Self,T>) {
            let copied = inherited?.contains(name) ?? (self[keyPath:path] == original[keyPath:path])
            guard copied else { return }
            if let previous, previous[keyPath:path] != self[keyPath:path] { return }
            fields.insert(name)
            result[keyPath:path] = current[keyPath:path]
        }
        field(.attendance, \.attendance)
        field(.state, \.state)
        field(.review, \.review)
        field(.studiedDay, \.studiedDay)
        field(.reviewDay, \.reviewDay)
        field(.attainedDay, \.attainedDay)
        field(.understanding, \.understanding)
        field(.reading, \.reading)
        field(.implementation, \.implementation)
        field(.judgment, \.judgment)
        field(.retention, \.retention)
        field(.next, \.next)
        field(.practice, \.practice)
        field(.material, \.material)
        result.inherited = fields
        return result
    }

    // A follow-up may keep its own evidence after the source has been
    // corrected. A dependent claim must not hide those other observations.
    private func projected(original: Self, current: Self?) -> Self {
        var result = resolving(original:original,current:current ?? Self())
        result.inherited = inherited
        guard result != self else { return result }
        // An earlier correction to "not started" cannot cancel a later,
        // independently confirmed class. Match the rule at report intake.
        if result.state == .notStarted, result.attendance == .attended,
           inherited?.contains(.state) == true, inherited?.contains(.attendance) == false {
            result.state = nil
        }
        if result.state == .independent || result.state == .retained {
            if !result.meetsRequirements { result.state = nil }
        }
        do { try result.validate() }
        catch Issue.later {
            if result.state == .retained { result.state = nil }
            result.retention = .init()
        } catch { /* Existing validation excludes contradictory legacy records. */ }
        return result
    }

    // Group first. Track the nearest live ancestor separately so deleting
    // an intermediate revision never changes the order or merges unit IDs.
    static func histories(in entries: [Self]) -> [[Self]] {
        var byID: [UUID: UUID] = [:], byTheme: [String: UUID] = [:], byUnit: [String: UUID] = [:]
        var sources: [UUID: (raw:Self, effective:Self?)] = [:]
        var histories: [UUID: [Self]] = [:]
        var order: [UUID] = []
        for entry in entries where byID[entry.id] == nil {
            let name = ProjectOverview.key(entry.theme)
            let themeKey = byTheme[name].flatMap { key -> UUID? in
                guard let previous = histories[key]?.last, previous.unitID.isEmpty else { return nil }
                return key
            }
            let key = entry.revises.flatMap { byID[$0] } ?? byUnit[entry.unitID] ?? themeKey ?? entry.id
            byID[entry.id] = key
            byTheme[name] = key
            if !entry.unitID.isEmpty { byUnit[entry.unitID] = key }
            let parent = entry.revises.flatMap { sources[$0] }
            if entry.deletedAt != nil {
                sources[entry.id] = (entry,parent?.effective)
                continue
            }
            let active = parent.map { entry.projected(original:$0.raw,current:$0.effective) } ?? entry
            sources[entry.id] = (entry,active)
            histories[key,default:[]].append(active)
            order.append(key)
        }
        var seen = Set<UUID>()
        return order.reversed().compactMap { seen.insert($0).inserted ? histories[$0] : nil }
    }

    static func latest(in entries: [Self]) -> [Self] {
        histories(in: entries).compactMap(\.last)
    }
}

struct LearningSummary {
    struct Axis: Equatable {
        let label: String
        let known: Int
        let achieved: Int
    }
    let histories: [[LearningEntry]]
    let latest: [LearningEntry]
    let retained: Int
    let axes: [Axis]

    // A new blank record can be the latest snapshot without erasing past
    // work. Only the opening decision uses this check, never scores or tasks.
    var hasFirstLessonHistory: Bool {
        histories.joined().contains { $0.unitID == LearningPlan.firstUnit && !$0.unstartedFirstLesson }
    }

    var canOfferFirstLesson: Bool {
        latest.allSatisfy(\.unstartedFirstLesson) && !hasFirstLessonHistory
    }

    func actionFocus(planned: TodayItem?) -> LearningEntry? {
        let next = latest.first { !$0.next.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if let next { return next }
        // Restoring a blank U01 must not hide an active unit or a planned task.
        if let active = latest.first(where:{ !$0.unstartedFirstLesson }) { return active }
        return planned == nil ? latest.first : nil
    }

    func record(for unit: LearningPlan.Unit) -> LearningEntry? {
        latest.first { $0.unitID == unit.id }
    }

    // An untouched unit is listed as never studied without inflating the
    // number of confirmed observations or inventing an achievement.
    func state(for unit: LearningPlan.Unit) -> LearningEntry.State? {
        guard let entry = record(for: unit) else { return .notStarted }
        guard (try? entry.validate()) != nil else { return nil }
        return entry.state
    }

    init(_ entries: [LearningEntry]) {
        histories = LearningEntry.histories(in: entries)
        latest = histories.compactMap(\.last)
        let valid = latest.filter { (try? $0.validate()) != nil }
        retained = valid.filter { $0.state == .retained }.count

        // Count the most recent confirmed value for each theme. No observations
        // and an observed zero are distinct. AI-only work is not an observation.
        func axis(_ label: String, _ result: (LearningEntry) -> Bool?) -> Axis {
            let observed = valid.compactMap(result)
            return Axis(label: label, known: observed.count, achieved: observed.filter { $0 }.count)
        }
        func own(_ evidence: LearningEntry.Evidence, in entry: LearningEntry) -> Bool? {
            switch evidence.level {
            case .unknown, .ai, .untested: return nil
            case .notDone, .hinted, .assisted, .reference: return false
            case .independent:
                // The official curriculum requires both a score and personal
                // evidence. Legacy free-form themes have no grading contract.
                if evidence.result == nil { return entry.unit == nil ? evidence.personal : nil }
                return evidence.passed
            }
        }
        axes = [
            axis("履修済み") { $0.attendance == .unknown ? nil : $0.attendance == .attended },
            axis("理解度・自力で説明") { own($0.understanding, in: $0) },
            axis("自力実装") { own($0.implementation, in: $0) },
            axis("復習済み") { $0.review == .unknown ? nil : $0.review == .done }
        ]
    }
}
