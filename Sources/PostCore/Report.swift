import Foundation

enum ReportKind:String,CaseIterable,Codable {
    case unit = "単元ID", chapter = "章", studyNext = "学習の次の作業"
    case theme = "学習テーマ", attendance = "履修済み候補", hint = "説明・ヒントあり"
    case explanationAssisted = "説明・支援あり", implementationAssisted = "実装・支援あり"
    case explanationReference = "説明・解答参照", implementationReference = "実装・解答参照"
    case untested = "実装・動作未確認"
    case implementationHint = "実装・ヒントあり", explain = "自力で説明した証拠", practice = "関連する実践", implemented = "自力実装の証拠"
    case notDone = "自力実装は未実施", review = "復習予定", development = "開発ログ"
    case stage = "現在の段階", acceptance = "完了条件", next = "次の作業", decision = "判断待ち"
    case ai = "AIの作業・検証", unclear = "未確認"
    var study:Bool {
        switch self {
        case .unit, .chapter, .studyNext, .theme, .attendance, .hint, .implementationHint, .explain,
             .practice, .implemented, .notDone, .review, .explanationAssisted, .implementationAssisted,
             .explanationReference, .implementationReference, .untested: return true
        default: return false
        }
    }
    var projectField:Bool { [.stage,.acceptance,.next,.decision].contains(self) }
}

struct ReportCandidate:Identifiable,Equatable,Codable {
    var id = UUID()
    var source:String
    // Build 32 reads the coarse category. New study fields keep their
    // precise classification in an optional field alongside the old key.
    private var category:ReportKind
    private var studyField:ReportKind?
    var value:String
    var included:Bool

    enum CodingKeys: String, CodingKey { case id, source, category = "kind", studyField, value, included }

    var kind: ReportKind {
        get { studyField ?? category }
        set {
            switch newValue {
            case .unit, .chapter, .studyNext: category = .theme; studyField = newValue
            case .explanationAssisted, .explanationReference: category = .hint; studyField = newValue
            case .implementationAssisted, .implementationReference: category = .implementationHint; studyField = newValue
            case .untested: category = .unclear; studyField = newValue
            default: category = newValue; studyField = nil
            }
        }
    }
    init(source: String, kind: ReportKind, value: String, included: Bool) {
        self.source = source
        self.category = kind
        self.value = value
        self.included = included
        self.kind = kind
    }
}
struct ConfirmedReport:Identifiable,Equatable,Codable {
    var id = UUID()
    let original:String
    let selected:[ReportCandidate]
    var project:String?
    let learningID:UUID?
    var previousProject:String?
}

struct ReportDraft:Equatable {
    let original:String
    var candidates:[ReportCandidate]
    var project:String?
    var confirmed = false
    var selected:[ReportCandidate] { candidates.filter(\.included) }
    var needsProject:Bool { selected.contains { $0.kind.projectField } }

    // Require a decision by the user for ambiguous owners. Neither an AI action
    // nor an unknown status is a proposed personal task.
    static func blockedOwner(_ text:String) -> ReportKind? {
        let t = text.lowercased().filter { !$0.isWhitespace }
        if ["未確認","不明","未確定","未定","かもしれ","？","?"].contains(where:t.contains) { return .unclear }
        if t.range(of:#"(codex|ai)(が|は|に(実装|委任|依頼|よる)|で実装|担当|生成)|(?:codex|ai)に.*(依頼|任せ|してもら|委任)"#,options:.regularExpression) != nil { return .ai }
        return nil
    }

    // Extract only words present in the input. Unrecognised clauses stay in the review.
    static func parse(_ input:String) -> Self {
        var output = Self(original:input,candidates:[])
        let labels:[(String,ReportKind)] = [
            ("単元ID",.unit),("単元",.unit),("章",.chapter),("学習の次の作業",.studyNext),
            ("学習テーマ",.theme),("テーマ",.theme),("関連実践",.practice),("開発ログ",.development),
            ("開発記録",.development),("段階",.stage),("現在の段階",.stage),("フェーズ",.stage),
            ("完了条件",.acceptance),("次の作業",.next),("次の行動",.next),("次の一手",.next),
            ("判断待ち",.decision),("判断事項",.decision),("復習予定",.review)]
        func add(_ source:String,_ kind:ReportKind,_ extracted:String? = nil) {
            let value = (extracted ?? source).trimmingCharacters(in:.whitespacesAndNewlines)
            guard !value.isEmpty else { return }
            output.candidates.append(.init(source:source,kind:kind,value:value,included:kind != .ai && kind != .unclear))
        }
        // Keep question marks and support/actor qualifiers until the sentence ends.
        let boundaries = CharacterSet(charactersIn:"。\n！!；;")
        let sentences = input.replacingOccurrences(of:"？",with:"？\n").replacingOccurrences(of:"?",with:"?\n")
        for sentence in sentences.components(separatedBy:boundaries) {
          let whole = sentence.trimmingCharacters(in:.whitespacesAndNewlines)
          if whole.hasSuffix("？") || whole.hasSuffix("?") { add(whole,.unclear); continue }
          let qualifier = LearningEntry.Evidence.qualification(in: whole)
          // A comma inside an explicit label is content until a new label begins.
          var fragments:[String] = []
          var labelled = false
          for fragment in sentence.components(separatedBy:"、") {
              let label = fragment.prefix { $0 != "：" && $0 != ":" }.trimmingCharacters(in:CharacterSet(charactersIn:"- *・\t#"))
              let starts = label.count < fragment.count && labels.contains { $0.0 == label }
              let continuesUnit = fragments.last.map { previous in
                  LearningPlan.units.contains { unit in
                      unit.title.contains("、") && (previous + "、" + fragment).contains(unit.title)
                  }
              } ?? false
              if (continuesUnit || (labelled && !starts)), let index = fragments.indices.last {
                  fragments[index] += "、" + fragment
              } else {
                  fragments.append(fragment)
                  labelled = starts
              }
          }
          for raw in fragments {
            let part = raw.trimmingCharacters(in:.whitespacesAndNewlines)
            guard !part.isEmpty else { continue }
            let lower = part.lowercased().filter { !$0.isWhitespace }
            func has(_ words:[String]) -> Bool { words.contains { lower.contains($0) } }
            if let separator = part.firstIndex(where:{ $0 == "：" || $0 == ":" }) {
                let prefix = String(part[..<separator]).trimmingCharacters(in:CharacterSet(charactersIn:"- *・\t#"))
                if let kind = labels.first(where:{ $0.0 == prefix })?.1 {
                    let body = String(part[part.index(after:separator)...])
                    if kind == .next || kind == .studyNext, let blocked = Self.blockedOwner(body) { add(part,blocked,body); continue }
                    if !body.trimmingCharacters(in:.whitespaces).isEmpty { add(part,kind,body) }
                    else { add(part,.unclear) }
                    continue
                }
            }
            if has(["未確認","不明","たぶん","かもしれ","できたか","未確定","未定","予定だった","かも","らしい"]) {
                add(part,.unclear); continue
            }
            let count = output.candidates.count
            if let range = part.range(of:"01-ToDo",options:.caseInsensitive) { add(part,.practice,String(part[range])) }
            let ai = has(["codexが","codexは","codex生成","codexによ","codexに委任","aiが","aiは","aiによ","aiに委任","ai生成","自動テスト","テストは","テストが","件通った","件合格"])
            let noImplementation = has(["実装していない","実装してない","実装は未","未実装","自力未実施","実装できな","まだ書いていない"])
            let writes = has(["実装","書いた","コードを書"])
            let explains = has(["説明","理解","言え","できた"])
            // Keep the full source for validation even after the candidate
            // is edited. A hint on a different skill can be explicitly denied.
            let separate = qualifier == .hinted && has(["ヒントなし","ヒント無し","ヒントを使わず"])
            let support = separate ? nil : qualifier
            let negated = has(["受けていな","受けなか","未履修","していない","しなかった","未実施","できな","未完了"])
            let pending = has(["予定","これから","つもり","次回は","受けたい","受けよう","希望","したい","だろう","てみたい","たら","できれば"])
            if ai { add(part,.ai) }
            if noImplementation && !ai { add(part,.notDone) }
            if !ai && !negated && !pending {
                for marker in ["の授業を受け","の講義を受け","を履修した","を受講した"] {
                    if let range = part.range(of:marker) {
                        let ending = String(part[range.upperBound...])
                        if marker.hasSuffix("受け") && !["","た","ました","て","たので"].contains(ending) { continue }
                        if marker.hasSuffix("した") && !ending.isEmpty { continue }
                        let name = String(part[..<range.lowerBound])
                        if !name.isEmpty { add(part,.theme,name) }
                        add(part,.attendance)
                        break
                    }
                }
                if writes || explains {
                    switch support {
                    case .reference: add(whole,writes ? .implementationReference : .explanationReference,part)
                    case .assisted: add(whole,writes ? .implementationAssisted : .explanationAssisted,part)
                    case .hinted: add(whole,writes ? .implementationHint : .hint,part)
                    case .untested where writes: add(whole,.untested,part)
                    default: break
                    }
                }
                if support == nil && has(["自力","自分で","独力","ヒントなし"]) {
                    if has(["実装した","書いた","実装できた"]) { add(part,.implemented) }
                    if has(["説明した","説明できた"]) { add(part,.explain) }
                }
            }
            if !ai && has(["復習する","復習予定","復習したい","復習しよう"]) { add(part,.review) }
            if !ai && !negated && !pending && has(["を決めた","を比較した","を見直した","方針を確認した"]) { add(part,.development) }
            if output.candidates.count == count {
                if !negated && !pending, part.range(of: #"^(?:第[0-9]+章\s*)?[UuEe][0-9]{2}(?:\s|$)"#,options:.regularExpression) != nil {
                    add(part,.theme)
                } else {
                    add(part,.unclear)
                }
            }
          }
        }
        let kinds = output.selected.map(\.kind)
        if kinds.contains(where: { $0 == .unit || $0 == .theme }),
           !kinds.contains(where: { $0 == .development || ($0.projectField && $0 != .next) }) {
            for index in output.candidates.indices where output.candidates[index].kind == .next {
                output.candidates[index].kind = .studyNext
            }
        }
        return output
    }
    enum Issue:String,LocalizedError {
        case confirm = "原文と採用する内容を確認してください。"
        case empty = "値のある候補を選んでください。未確認・AIの作業は原文だけに残します。"
        case project = "段階・条件・次の作業・判断を登録する案件を指定してください。"
        case duplicate = "同じ報告はすでに登録されています。"
        case conflicting = "複数のテーマや異なる判定を含んでいます。一つに絞り、内容を確認してください。"
        case ownership = "AIの担当や未確認の作業は、本人の次の作業として登録できません。"
        case attendance = "希望・質問・予定・未確認の文は履修済みとして登録できません。"
        case attribution = "自力の実績には、本人が説明した内容や書いた処理の具体的な証拠が必要です。"
        case source = "原文と候補が対応していません。もう一度抽出してください。"
        var errorDescription:String? { rawValue }
    }
    // Resolve only the reviewed identity fields. Never guess a unit from
    // unrelated code examples, reports, dates or the order of lessons.
    func studyIdentity() throws -> (theme:String, unit:LearningPlan.Unit?, chapter:Int?) {
        func one(_ kind:ReportKind) throws -> String {
            let values = Set(selected.filter { $0.kind == kind }.map {
                $0.value.trimmingCharacters(in:.whitespacesAndNewlines)
            })
            guard values.count <= 1 else { throw Issue.conflicting }
            return values.first ?? ""
        }
        var theme = try one(.theme)
        let rawID = try one(.unit)
        let rawChapter = try one(.chapter)
        let identity = rawID + " " + theme
        func matches(_ pattern:String, in value:String) throws -> [String] {
            let expression = try NSRegularExpression(pattern:pattern)
            return expression.matches(in:value,range:NSRange(value.startIndex...,in:value)).compactMap {
                guard let range = Range($0.range,in:value) else { return nil }
                return String(value[range])
            }
        }
        var ids = Set(try matches(#"(?<![a-zA-Z0-9])[UuEe][0-9]+(?![a-zA-Z0-9])"#, in:identity).map { $0.uppercased() })
        guard rawID.isEmpty || rawID.range(of:#"^[UuEe][0-9]{2}(?:\s|$)"#,options:.regularExpression) != nil
        else { throw LearningEntry.Issue.unit }
        let chapters = try matches(#"第[0-9]+章"#, in:identity)
        var numbers = Set(chapters.map { String($0.dropFirst().dropLast()) })
        if !rawChapter.isEmpty {
            let number = rawChapter.hasPrefix("第") && rawChapter.hasSuffix("章") ?
                String(rawChapter.dropFirst().dropLast()) : rawChapter
            numbers.insert(number)
        }
        guard numbers.count <= 1 else { throw Issue.conflicting }
        let chapter = numbers.first.flatMap(Int.init)
        guard numbers.isEmpty || (chapter.map { (1...LearningPlan.chapters.count).contains($0) } ?? false)
        else { throw LearningEntry.Issue.unit }

        if let exact = LearningPlan.units.first(where:{ $0.title == theme }) { ids.insert(exact.id) }
        guard ids.count <= 1 else { throw Issue.conflicting }
        guard let id = ids.first else { return (theme,nil,chapter) }
        guard let unit = LearningPlan.unit(id), chapter == nil || chapter == unit.chapter else {
            throw LearningEntry.Issue.unit
        }
        let content = theme.isEmpty ? rawID : theme
        theme = content.replacingOccurrences(of:#"^(?:第[0-9]+章\s*)?[UuEe][0-9]{2}[\s:：・/／-]*"#, with:"", options:.regularExpression)
        if theme.isEmpty { theme = unit.title }
        if LearningPlan.units.contains(where:{ $0.id != id && $0.title == theme }) { throw Issue.conflicting }
        return (theme,unit,unit.chapter)
    }

    func studyEntry() throws -> LearningEntry? {
        let values = selected.filter { $0.kind.study }
        guard !values.isEmpty else { return nil }
        var entry = LearningEntry()
        func single(_ type:ReportKind) throws -> String? {
            let all = Set(values.filter { $0.kind == type }.map { $0.value.trimmingCharacters(in:.whitespacesAndNewlines) })
            guard all.count <= 1 else { throw Issue.conflicting }
            return all.first
        }
        let identity = try studyIdentity()
        entry.theme = identity.theme
        entry.unitID = identity.unit?.id ?? ""
        entry.chapter = identity.chapter
        entry.practice = try single(.practice) ?? ""
        for claim in values where claim.kind == .attendance {
            for statement in [claim.source,claim.value] {
                let terms = ["受けたい","受ける予定","未履修","希望","受けていない","まだ","予定","たぶん","らしい","だろう","かも","未実施","受けよう","受けなかった","履修していない","未受講","受講していない"]
                guard !terms.contains(where:statement.contains),Self.blockedOwner(statement) == nil else { throw Issue.attendance }
            }
            entry.attendance = .attended
        }
        func qualified(_ kinds: [(ReportKind,LearningEntry.Level)]) throws -> LearningEntry.Evidence {
            var claim = LearningEntry.Evidence()
            for (kind,level) in kinds {
                if let text = try single(kind) {
                    guard claim.level == .unknown else { throw Issue.conflicting }
                    claim = .init(level:level,note:text)
                }
            }
            return claim
        }
        entry.understanding = try qualified([(.hint,.hinted),(.explanationAssisted,.assisted),(.explanationReference,.reference)])
        entry.implementation = try qualified([(.notDone,.notDone),(.implementationHint,.hinted),(.implementationAssisted,.assisted),
                                              (.implementationReference,.reference),(.untested,.untested)])
        for c in values where c.kind == .implemented || c.kind == .explain {
            let evidence = LearningEntry.Evidence(level:.independent,note:c.value)
            let rejected = ["codex","aiが","ヒントあり","未実施","自分ではまだ","実装していない","未確認","テストは","件通った"]
            let originalEvidence = LearningEntry.Evidence(level:.independent,note:c.source)
            guard originalEvidence.personal, Self.blockedOwner(c.source) == nil,
                  Self.blockedOwner(c.value) == nil, !rejected.contains(where:{ c.source.lowercased().contains($0) || c.value.lowercased().contains($0) }),
                  evidence.personal else { throw Issue.attribution }
            if c.kind == .implemented {
                guard entry.implementation.level == .unknown else { throw Issue.conflicting }
                entry.implementation = evidence
            } else {
                guard entry.understanding.level == .unknown else { throw Issue.conflicting }
                entry.understanding = evidence
            }
        }
        if let text = try single(.review) { entry.review = .planned; entry.next = text }
        if let text = try single(.studyNext) { entry.next = text }
        try entry.validate()
        return entry
    }
}

extension LearningEntry {
    // Two reports can independently confirm the same fact. Only fields the
    // learner actually accepted in this report override the copy-by-value rule.
    func recordingInheritance(from parent: Self, selected: [ReportCandidate]) -> Self {
        guard inherited == nil else { return self }
        var row = resolving(original:parent,current:parent)
        for candidate in selected where candidate.included {
            switch candidate.kind {
            case .attendance: row.inherited?.remove(.attendance)
            case .studyNext: row.inherited?.remove(.next)
            case .practice: row.inherited?.remove(.practice)
            case .review: row.inherited?.subtract([.review,.next,.reviewDay,.retention])
            case .hint, .explanationAssisted, .explanationReference, .explain:
                row.inherited?.remove(.understanding)
            case .notDone, .implementationHint, .implementationAssisted, .implementationReference, .untested, .implemented:
                row.inherited?.remove(.implementation)
            default: break
            }
        }
        return row
    }
}

extension DevData {
    mutating func addLearning(_ proposed:LearningEntry) throws {
        try addLearning(proposed, selected:[])
    }
    private mutating func addLearning(_ proposed:LearningEntry, selected:[ReportCandidate]) throws {
        var entry = proposed
        try entry.validate()
        if let unit = entry.unit { entry.chapter = unit.chapter }
        let all = learning ?? []
        if let parent = entry.revises, let prior = all.first(where: { $0.id == parent }),
           prior.unit != nil && prior.unitID != entry.unitID {
            throw LearningEntry.Issue.unit
        }
        guard entry.deletedAt == nil, !all.contains(where:{ $0.id == entry.id }) else {
            throw DevArchive.Issue.stale
        }
        if let id = entry.revises {
            guard let original = LearningEntry.latest(in:all).first(where:{ $0.id == id }),
                  original.editStamp == entry.editStamp else { throw DevArchive.Issue.stale }
            entry.inherited = nil
            entry = entry.recordingInheritance(from:original,selected:selected)
        } else { entry.inherited = nil }
        entry.editStamp = nil
        learning = all + [entry]
    }
    mutating func accept(_ draft:ReportDraft) throws {
        typealias Issue = ReportDraft.Issue
        guard draft.confirmed else { throw Issue.confirm }
        func key(_ raw:String) -> String {
            raw.precomposedStringWithCanonicalMapping.components(separatedBy:.whitespacesAndNewlines)
                .filter { !$0.isEmpty }.joined(separator:" ")
        }
        let original = key(draft.original)
        guard !original.isEmpty, !draft.selected.isEmpty, draft.selected.allSatisfy({
            $0.kind != .unclear && $0.kind != .ai && !key($0.value).isEmpty
        }) else { throw Issue.empty }
        guard draft.selected.allSatisfy({ !$0.source.isEmpty && draft.original.contains($0.source) }) else { throw Issue.source }
        guard !(reports ?? []).contains(where:{ key($0.original) == original }) else { throw Issue.duplicate }
        for next in draft.selected where next.kind == .next || next.kind == .studyNext {
            guard ReportDraft.blockedOwner(next.value) == nil && ReportDraft.blockedOwner(next.source) == nil else {
                throw Issue.ownership
            }
        }
        guard !draft.needsProject || draft.project?.isEmpty == false else { throw Issue.project }
        var study = try draft.studyEntry()
        let latest = LearningEntry.latest(in: learning ?? [])
        if let patch = study, let original = latest.first(where: {
            !patch.unitID.isEmpty && $0.unitID == patch.unitID
        }) ?? latest.first(where:{
            $0.unitID.isEmpty && ProjectOverview.key($0.theme) == ProjectOverview.key(patch.theme)
        }) {
            var revised = original.revision()
            if let unit = patch.unit { revised.selectUnit(unit.id) }
            if patch.chapter != nil { revised.chapter = patch.chapter }
            if !patch.next.isEmpty { revised.next = patch.next }
            if patch.attendance != .unknown {
                revised.attendance = patch.attendance
                if revised.state == .notStarted { revised.state = nil }
            }
            if !patch.practice.isEmpty { revised.practice = patch.practice }
            if patch.implementation.level != .unknown { revised.implementation = patch.implementation }
            if patch.understanding.level != .unknown { revised.understanding = patch.understanding }
            if patch.review == .planned {
                revised.selectReview(.planned)
                revised.next = patch.next
                revised.reviewDay = ""
                revised.retention = .init()
                if revised.state == .retained { revised.state = nil }
            }
            if revised.state == .independent || revised.state == .retained {
                if !revised.meetsRequirements {
                    revised.state = nil
                }
            }
            study = revised
        }
        var proposed = self
        if let study { try proposed.addLearning(study,selected:draft.selected) }
        if draft.needsProject, let project = draft.project {
            let old = cases[project]
            var details = old ?? CaseDetails()
            for kind in [ReportKind.stage,.acceptance,.next,.decision] {
                let values = draft.selected.filter { $0.kind == kind }.map(\.value)
                guard !values.isEmpty else { continue }
                let text = values.joined(separator:"\n")
                switch kind {
                case .stage: guard values.count == 1 else { throw Issue.conflicting }; details.stage = text
                case .acceptance: details.acceptance = text
                case .decision: details.decision = text
                case .next: details.proposedNext = text
                default: break
                }
            }
            try proposed.updateCase(project,from:old,to:details)
        }
        let record = ConfirmedReport(original:draft.original,selected:draft.selected,project:draft.project,learningID:study?.id)
        proposed.reports = (reports ?? []) + [record]
        self = proposed
    }
}
