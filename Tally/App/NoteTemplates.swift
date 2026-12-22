import Foundation
import SwiftUI

/// A ready-made note to start from. Creating one makes an ordinary note with this text,
/// named after the template; nothing else remembers where it came from.
struct NoteTemplate: Identifiable, Equatable {
    let id: String
    let title: String
    let text: String

    /// The end of the first line with an amount to change, in UTF-16 units: not a heading,
    /// comment or blank line, and holding a digit. The cursor goes there when the note opens.
    var cursorOffset: Int {
        var offset = 0
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let isText = trimmed.isEmpty || trimmed.hasPrefix("#") || trimmed.hasPrefix("//")
            if !isText, trimmed.contains(where: \.isNumber) { return offset + line.utf16.count }
            offset += line.utf16.count + 1
        }
        return 0
    }
}

/// The templates in the "New from Template" menus, in menu order. Vietnamese, using whole
/// numbers and amount shorthand only, so every line reads the same in a comma-decimal and a
/// period-decimal Number Format.
enum NoteTemplates {
    static let all: [NoteTemplate] = [tripSplit, monthlyBudget, loanComparison, savings, gold]

    static let tripSplit = NoteTemplate(id: "trip-split", title: "Chia tiền chuyến đi", text: """
        # Đà Lạt 3 ngày 2 đêm
        // Ai trả khoản nào thì gắn tên người đó
        Xe khách: 900K #an
        Homestay: 2tr4 #minh
        Ăn tối 650K #lan
        Cà phê 180K #an
        Vé tham quan 450K #lan
        Đặc sản mang về 520K #minh
        Cả chuyến: total
        Mỗi người: prev / 3

        An đã trả: #an total
        Minh đã trả: #minh total
        Lan đã trả: #lan total

        // Ai chuyển cho ai bao nhiêu
        chia đều #an #minh #lan
        """)

    static let monthlyBudget = NoteTemplate(id: "monthly-budget", title: "Ngân sách tháng", text: """
        # Thu nhập
        Lương: 18tr
        Thưởng: 1tr5
        thu = line2 + line3

        # Chi tiêu
        Tiền nhà: 5tr
        Điện nước: 850K
        Đi chợ: 3tr2
        Xăng xe: 600K
        Internet: 250K
        Ăn ngoài: 1tr2
        Tổng chi: total
        chi = prev

        # Còn lại
        còn = thu - chi
        Tỷ lệ còn lại: còn as a % of thu
        """)

    static let loanComparison = NoteTemplate(id: "loan-comparison", title: "So sánh khoản vay", text: """
        # Vay mua nhà, trả góp hằng tháng
        // Lãi suất tính theo %/năm
        tiền_vay = 1 tỷ 2 vnd
        lãi_A = 9
        năm_A = 20
        lãi_B = 8
        năm_B = 20
        lãi_C = 10
        năm_C = 15

        Trả A: vay tiền_vay lãi (lãi_A)% trong (năm_A) năm
        Trả B: vay tiền_vay lãi (lãi_B)% trong (năm_B) năm
        Trả C: vay tiền_vay lãi (lãi_C)% trong (năm_C) năm
        Lãi A: tổng lãi vay tiền_vay (lãi_A)% (năm_A) năm
        Lãi B: tổng lãi vay tiền_vay (lãi_B)% (năm_B) năm
        Lãi C: tổng lãi vay tiền_vay (lãi_C)% (năm_C) năm

        // Số dương: B (hoặc C) trả ít lãi hơn A
        Chênh lệch lãi A − B: line14 − line15
        Chênh lệch lãi A − C: line14 − line16
        """)

    static let savings = NoteTemplate(id: "savings", title: "Tiết kiệm và lãi", text: """
        # Gửi tiết kiệm
        // Lãi suất tính theo %/năm
        gốc = 200tr vnd
        lãi_suất = 6
        số_năm = 3
        Cuối kỳ: gửi gốc (lãi_suất)% (số_năm) năm
        Tiền lãi: lãi kép gốc (lãi_suất)% (số_năm) năm
        // Tái tục mỗi 6 tháng
        gửi gốc (lãi_suất)% (số_năm) năm kỳ hạn 6 tháng

        # Góp thêm mỗi tháng
        tiền_góp = 5tr vnd
        góp tiền_góp mỗi tháng (lãi_suất)% (số_năm) năm
        Tiền đã góp: tiền_góp x 12 x số_năm

        # Mục tiêu
        mục_tiêu = 500tr vnd
        có = line6 + line13
        // Số dương: đã vượt mục tiêu
        Chênh lệch so với mục tiêu: có − mục_tiêu
        """)

    static let gold = NoteTemplate(id: "gold", title: "Mua vàng", text: """
        # Giá vàng
        // Giá PNJ, cần mạng để cập nhật
        số_chỉ = 2
        Mua: (số_chỉ) chỉ vàng
        Bán lại: (số_chỉ) chỉ vàng mua vào
        5 chỉ vàng nhẫn

        # Một lượng SJC
        1 lượng vàng
        Đổi sang USD: line9 to USD

        # Với số tiền đang có
        ngân_sách = 50tr vnd
        Mua được khoảng: ngân_sách sang chỉ vàng
        """)
}

/// Where a "New from Template" menu sits. Each place opens the new note in one editor.
enum NoteTemplateMenuPlace: CaseIterable {
    case notesDropdown, fileMenu, quickNotesMenu, quickMoreActions

    /// The editor that gets the cursor. The File menu has none: it opens the full window.
    var surface: TallyWorkspace.Surface? {
        switch self {
        case .notesDropdown: .workspace
        case .fileMenu: nil
        case .quickNotesMenu, .quickMoreActions: .quick
        }
    }
}

/// One item of a "New from Template" menu: what it says and what choosing it does.
struct NoteTemplateMenuEntry {
    let title: String
    let choose: () -> Void
}

/// Lets tests see each template menu the app shows, with the actions its items run.
@MainActor
enum NoteTemplateMenuProbe {
    static var didAppear: ((NoteTemplateMenuPlace, [NoteTemplateMenuEntry]) -> Void)?
}

/// A "New from Template" menu listing every template. `then` runs after a note is made,
/// for a dropdown that closes itself.
struct NoteTemplateMenu<Label: View>: View {
    let place: NoteTemplateMenuPlace
    let workspace: TallyWorkspace
    var then: () -> Void = {}
    @ViewBuilder let label: () -> Label

    var entries: [NoteTemplateMenuEntry] {
        NoteTemplates.all.map { template in
            NoteTemplateMenuEntry(title: template.title) { [workspace, place, then] in
                workspace.createNote(from: template, on: place.surface)
                then()
            }
        }
    }

    var body: some View {
        let entries = entries
        Menu {
            ForEach(entries.indices, id: \.self) { index in
                Button(entries[index].title, action: entries[index].choose)
            }
        } label: {
            label()
        }
        .onAppear { NoteTemplateMenuProbe.didAppear?(place, entries) }
    }
}

extension NoteTemplateMenu where Label == Text {
    init(place: NoteTemplateMenuPlace, workspace: TallyWorkspace) {
        self.init(place: place, workspace: workspace) { Text("New from Template") }
    }
}

/// File → New Notepad and New from Template. Lives here, not in `TallyScenes.swift`, so tests can host it.
struct NewNotepadCommands: View {
    let workspace: TallyWorkspace

    var body: some View {
        Button("New Notepad") {
            workspace.library.create()
            workspace.showWindow()
        }
        .keyboardShortcut("n")
        NoteTemplateMenu(place: .fileMenu, workspace: workspace)
    }
}
