import SwiftUI

/// A box with a title, like the web admin's.
struct Panel<Content: View, Aside: View>: View {
    let title: String?
    @ViewBuilder let aside: Aside
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).type(17, 600).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 12)
                    aside.type(13).foregroundStyle(Color.quiet).multilineTextAlignment(.trailing)
                }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.panel, in: .rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.line) }
    }
}
extension Panel where Aside == Text {
    init(_ title: String?, _ aside: String = "", @ViewBuilder content: () -> Content) { self.title = title; self.aside = Text(aside); self.content = content() }
}
extension Panel {
    init(_ title: String, @ViewBuilder aside: () -> Aside, @ViewBuilder content: () -> Content) { self.title = title; self.aside = aside(); self.content = content() }
}

/// A screen: 1618 and its title at the top, panels below, pull to refresh.
struct Screen<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @ObservedObject private var store = Store.shared
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("1618").type(13, 700, wide: true).foregroundStyle(Color.quiet)
                        Text(title).type(30, 700, wide: true).accessibilityAddTraits(.isHeader)
                    }
                    Spacer()
                    if let p = store.data?.place {
                        TimelineView(.everyMinute) { t in
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(p.city) \(clock(t.date, in: p.tz))")
                                if store.failed != nil { Text("Offline").foregroundStyle(Color.bad) }
                            }.type(13).foregroundStyle(Color.quiet).monospacedDigit()
                        }
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 6)
                if store.data != nil { content } else { Waiting() }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.paper)
        .foregroundStyle(Color.ink)
        .refreshable { await store.refresh() }
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct Waiting: View {
    @ObservedObject private var store = Store.shared
    @State private var slow = false
    var body: some View {
        VStack(spacing: 14) {
            if let why = store.failed {
                Text(why).multilineTextAlignment(.center)
                Act("Try again") { await store.refresh() }
            } else {
                ProgressView().tint(Color.quiet)
                if slow { Text("The database may be waking up.") }
            }
        }
        .type(14).foregroundStyle(Color.quiet)
        .frame(maxWidth: .infinity, minHeight: 320)
        .task { try? await Task.sleep(for: .seconds(4)); slow = true }
    }
}

/// A button that shows it's working and can't be pressed twice.
struct Act: View {
    enum Kind { case primary, signal, plain, quiet, danger }
    let label: String, icon: String?, kind: Kind, full: Bool
    let run: () async -> Void
    @State private var busy = false
    @Environment(\.isEnabled) private var enabled

    init(_ label: String, icon: String? = nil, _ kind: Kind = .plain, full: Bool = false, run: @escaping () async -> Void) {
        self.label = label; self.icon = icon; self.kind = kind; self.full = full; self.run = run
    }
    private var ink: Color { switch kind { case .primary: .paper; case .signal: .white; case .plain: .ink; case .quiet: .quiet; case .danger: .bad } }
    private var fill: Color { switch kind { case .primary: .ink; case .signal: .signal; case .plain: .soft; case .quiet: .clear; case .danger: .bad.opacity(0.12) } }

    var body: some View {
        Button {
            busy = true
            Task { await run(); busy = false }
        } label: {
            HStack(spacing: 6) {
                if busy { ProgressView().controlSize(.mini).tint(ink) } else if let icon { Image(systemName: icon).imageScale(.small) }
                Text(label)
            }
            .type(15, 550)
            .foregroundStyle(ink)
            .padding(.horizontal, kind == .quiet ? 8 : 14)
            .frame(maxWidth: full ? .infinity : nil, minHeight: 44)
            .background(fill, in: .rect(cornerRadius: 10))
            .contentShape(.rect)
        }
        .buttonStyle(Press())
        .disabled(busy)
        .opacity(enabled ? 1 : 0.45)
    }
}

struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.6 : 1) }
}

struct Chip: View {
    let label: String, on: Bool
    let tap: () -> Void
    init(_ label: String, on: Bool = false, tap: @escaping () -> Void) { self.label = label; self.on = on; self.tap = tap }
    var body: some View {
        Button(action: tap) {
            Text(label).type(14).lineLimit(1)
                .foregroundStyle(on ? Color.paper : Color.ink)
                .padding(.horizontal, 13).frame(minHeight: 36)
                .background(on ? Color.ink : .clear, in: .capsule)
                .overlay { Capsule().strokeBorder(on ? Color.ink : Color.line) }
                .padding(.vertical, 4).contentShape(.rect)
        }
        .buttonStyle(Press())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Lays chips out like words, wrapping onto new lines.
struct Wrap: Layout {
    var gap: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(subviews, proposal.width ?? .infinity).size }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, place(subviews, b.width).at) { v.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: .init(width: b.width, height: nil)) }
    }
    private func place(_ s: Subviews, _ width: CGFloat) -> (at: [CGPoint], size: CGSize) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, most: CGFloat = 0, at: [CGPoint] = []
        for v in s {
            let z = v.sizeThatFits(.init(width: width, height: nil))
            if x > 0, x + z.width > width { x = 0; y += row; row = 0 }
            at.append(CGPoint(x: x, y: y))
            x += z.width + gap; row = max(row, z.height); most = max(most, x - gap)
        }
        return (at, CGSize(width: most, height: y + row))
    }
}

struct Dot: View {
    enum Tone { case good, bad, off, signal }
    let tone: Tone
    var body: some View {
        Circle().fill(tone == .good ? Color.good : tone == .bad ? .bad : tone == .signal ? .signal : .clear)
            .overlay { if tone == .off { Circle().strokeBorder(Color.quiet) } }
            .frame(width: 8, height: 8)
            .accessibilityHidden(true)
    }
}

struct Rule: View { var body: some View { Color.line.frame(height: 1) } }

struct Nothing: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).type(14).foregroundStyle(Color.quiet).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 20) }
}

struct Field: ViewModifier {
    @FocusState private var on: Bool
    func body(content: Content) -> some View {
        content.type(16).focused($on)
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(Color.paper, in: .rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(on ? Color.quiet : Color.line) }
    }
}
extension View {
    func field() -> some View { modifier(Field()) }
    func quiet(_ size: CGFloat = 13) -> some View { type(size).foregroundStyle(Color.quiet) }
}

/// Rows with thin lines between them.
struct Rows<T, ID: Hashable, Row: View>: View {
    let items: [T], id: KeyPath<T, ID>
    @ViewBuilder let row: (T) -> Row
    init(_ items: [T], id: KeyPath<T, ID>, @ViewBuilder row: @escaping (T) -> Row) { self.items = items; self.id = id; self.row = row }
    var body: some View {
        VStack(spacing: 0) {
            ForEach(items, id: id) { item in
                if item[keyPath: id] != items.first?[keyPath: id] { Rule() }
                row(item).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10)
            }
        }
    }
}
extension Rows where T: Identifiable, ID == T.ID { init(_ items: [T], @ViewBuilder row: @escaping (T) -> Row) { self.init(items, id: \.id, row: row) } }
