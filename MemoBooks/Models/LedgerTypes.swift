import Foundation

enum TransactionKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case expense, income
    var id: String { rawValue }
    var title: String { self == .expense ? "지출" : "수입" }
}

// Expense cases mirror datasets/category-classification/v0.2/categories.json (20 fixed IDs).
// Raw values are the Korean names persisted in SwiftData and backups.
enum ExpenseCategory: String, CaseIterable, Identifiable {
    case food = "식비", cafe = "카페·간식", groceries = "장보기·생필품", transport = "교통", vehicle = "차량"
    case shopping = "쇼핑", culture = "문화·취미", exercise = "운동", medical = "의료·건강", beauty = "미용"
    case education = "교육", telecom = "통신", subscription = "구독", housing = "주거·공과금", travel = "여행"
    case insurance = "보험", giftEvent = "선물·경조사", dues = "회비·모임", taxFee = "세금·수수료", other = "기타"
    case salary = "급여", allowance = "용돈", sideJob = "부수입", incomeOther = "기타 수입"
    var id: String { rawValue }

    // Names used before the 20-category expansion; stored rows and old backups may still carry them.
    static let legacyNames: [String: Self] = ["카페": .cafe, "문화": .culture, "의료": .medical, "주거": .housing]

    init?(stored name: String) {
        guard let value = Self(rawValue: name) ?? Self.legacyNames[name] else { return nil }
        self = value
    }

    /// Current name for a stored category string (legacy names upgraded, unknown names kept as-is).
    static func normalized(_ name: String) -> String { Self(stored: name)?.rawValue ?? name }

    /// category_id used by the classification dataset and the Spring AI backend.
    var serverID: String? {
        switch self {
        case .food: "food"
        case .cafe: "cafe_snack"
        case .groceries: "groceries"
        case .transport: "transport"
        case .vehicle: "vehicle"
        case .shopping: "shopping"
        case .culture: "culture_hobby"
        case .exercise: "exercise"
        case .medical: "medical"
        case .beauty: "beauty"
        case .education: "education"
        case .telecom: "telecom"
        case .subscription: "subscription"
        case .housing: "housing"
        case .travel: "travel"
        case .insurance: "insurance"
        case .giftEvent: "gift_event"
        case .dues: "dues"
        case .taxFee: "tax_fee"
        case .other: "other"
        case .salary, .allowance, .sideJob, .incomeOther: nil
        }
    }

    init?(serverID: String) {
        guard let value = Self.allCases.first(where: { $0.serverID == serverID }) else { return nil }
        self = value
    }

    var kind: TransactionKind {
        switch self {
        case .salary, .allowance, .sideJob, .incomeOther: .income
        default: .expense
        }
    }
    static func categories(for kind: TransactionKind) -> [Self] { allCases.filter { $0.kind == kind } }
    static func fallback(for kind: TransactionKind) -> Self { kind == .income ? .incomeOther : .other }
    var icon: String {
        switch self {
        case .food: "fork.knife"
        case .cafe: "cup.and.saucer.fill"
        case .groceries: "cart.fill"
        case .transport: "bus.fill"
        case .vehicle: "car.fill"
        case .shopping: "bag.fill"
        case .culture: "ticket.fill"
        case .exercise: "figure.run"
        case .medical: "cross.case.fill"
        case .beauty: "scissors"
        case .education: "book.fill"
        case .telecom: "antenna.radiowaves.left.and.right"
        case .subscription: "repeat"
        case .housing: "house.fill"
        case .travel: "airplane"
        case .insurance: "umbrella.fill"
        case .giftEvent: "gift.fill"
        case .dues: "person.3.fill"
        case .taxFee: "building.columns.fill"
        case .other: "ellipsis"
        case .salary: "briefcase.fill"
        case .allowance: "wonsign.circle.fill"
        case .sideJob: "laptopcomputer"
        case .incomeOther: "arrow.down.left"
        }
    }
}

/// Decision from POST /classify on the Spring AI backend (backend/).
enum ServerClassification: Equatable {
    case classified(ExpenseCategory)
    case needsReview
    case notExpense
    case outOfScope

    private struct Body: Decodable {
        let decision: String
        let category_id: String?
    }

    /// Anything unexpected (bad JSON, unknown decision/ID, income category) is treated as needsReview.
    static func decode(_ data: Data) -> Self {
        guard let body = try? JSONDecoder().decode(Body.self, from: data) else { return .needsReview }
        switch body.decision {
        case "classified":
            guard let id = body.category_id, let category = ExpenseCategory(serverID: id) else { return .needsReview }
            return .classified(category)
        case "not_expense": return .notExpense
        case "out_of_scope": return .outOfScope
        default: return .needsReview
        }
    }
}

struct BackupRecord: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let amount: Int
    let category: String
    let memo: String
    let date: Date
    let createdAt: Date
    let isAiClassified: Bool
    let kind: TransactionKind
    // Personal-RAG metadata; optional so older backups (without the keys) still decode.
    var rawInput: String? = nil
    var isCategoryUserConfirmed: Bool? = nil
}

struct LedgerBackup: Codable, Sendable {
    let version: Int
    let exportedAt: Date
    let records: [BackupRecord]
}

enum BackupFailure: LocalizedError {
    case invalid(String)
    var errorDescription: String? {
        switch self { case .invalid(let message): message }
    }
}

enum BackupCodec {
    static let maximumBytes = 20 * 1024 * 1024
    static let maximumRecords = 50_000

    static func encode(_ records: [BackupRecord]) throws -> Data {
        try validate(records)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(LedgerBackup(version: 1, exportedAt: .now, records: records))
        guard data.count <= maximumBytes else { throw BackupFailure.invalid("백업 크기가 20MB를 넘어요. CSV 내보내기로도 기록을 보관할 수 있어요") }
        return data
    }

    static func decode(_ data: Data) throws -> LedgerBackup {
        guard data.count <= maximumBytes else { throw BackupFailure.invalid("20MB 이하의 백업을 선택해 주세요") }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup: LedgerBackup
        do { backup = try decoder.decode(LedgerBackup.self, from: data) }
        catch { throw BackupFailure.invalid("메모가계부 JSON 백업 파일인지 확인해 주세요") }
        guard backup.version == 1 else { throw BackupFailure.invalid("지원하지 않는 백업 버전이에요") }
        try validate(backup.records)
        return backup
    }

    static func validate(_ records: [BackupRecord]) throws {
        guard records.count <= maximumRecords else { throw BackupFailure.invalid("백업은 최대 5만 건까지 지원해요") }
        var ids = Set<UUID>()
        for record in records {
            guard ids.insert(record.id).inserted else { throw BackupFailure.invalid("백업 안에 중복된 기록 ID가 있어요") }
            guard record.amount > 0, record.amount <= DraftValidation.maximumAmount,
                  !record.memo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  record.memo.count <= 500, (record.rawInput?.count ?? 0) <= 500,
                  let category = ExpenseCategory(stored: record.category), category.kind == record.kind,
                  record.date.timeIntervalSince1970.isFinite,
                  (0...32_503_680_000).contains(record.date.timeIntervalSince1970),
                  (0...32_503_680_000).contains(record.createdAt.timeIntervalSince1970) else {
                throw BackupFailure.invalid("금액·메모·날짜 또는 분류가 올바르지 않은 기록이 있어요")
            }
        }
    }

    static let csvHeader = "date,kind,category,amount,memo,raw_input"

    /// UTF-8 BOM (Excel Korean) + RFC 4180: cells with comma, quote or line break are quoted, quotes doubled.
    /// Text starting with = + - @ gets a leading ' because quoting alone does not stop formula execution.
    static func csv(_ records: [BackupRecord]) -> String {
        func cell(_ text: String) -> String {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let safe = ["=", "+", "-", "@"].contains(String(trimmed.prefix(1))) ? "'" + text : text
            // Guarded (formula-like) cells are always quoted too, so the ' prefix is kept as text.
            guard safe != text || safe.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return safe }
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let rows = records.map { r in
            [DraftValidation.dateText(r.date), r.kind.rawValue, r.category, String(r.amount), r.memo, r.rawInput ?? ""]
                .map(cell).joined(separator: ",")
        }
        return "\u{FEFF}" + ([csvHeader] + rows).joined(separator: "\r\n")
    }
}

// Only value snapshots cross threads; SwiftData models and contexts stay on their owning actor.
enum BackupFiles {
    static func export(_ records: [BackupRecord], csv: Bool) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            let sorted = records.sorted { $0.date < $1.date }
            return csv ? Data(BackupCodec.csv(sorted).utf8) : try BackupCodec.encode(sorted)
        }.value
    }

    static func read(_ url: URL) async throws -> LedgerBackup {
        try await Task.detached(priority: .userInitiated) {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let data = try handle.read(upToCount: BackupCodec.maximumBytes + 1) ?? Data()
            return try BackupCodec.decode(data)
        }.value
    }
}
