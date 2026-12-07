import RailsideCore
import SwiftUI

/// Content of the expanded notch (left of the rail). It draws no background:
/// it sits inside the black notch shape owned by `NotchRootView`.
/// The rings on the rail are the navigation; modules sharing a ring (see
/// `ModuleRegistry.groupLayout`) get a small tab bar to switch between them.
struct PanelContent: View {
    let context: ModuleContext

    private var state: NotchState { context.state }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if state.selectedGroup.count > 1 {
                GroupTabBar(context: context)
            }
            Group {
                if let module = state.selectedModule {
                    module.content(context).id(module.id)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            footer
        }
        .padding(.leading, 18)
        .padding(.trailing, 4)
        .padding(.vertical, 14)
    }

    private var header: some View {
        HStack(spacing: 8) {
            if let module = state.selectedModule {
                Image(systemName: module.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }
            Text(state.selectedModule?.title ?? "Railside")
                .font(.system(size: 15, weight: .semibold))
            Spacer()
            if let machine = context.store.snapshot?.machine {
                Circle().fill(Theme.green).frame(width: 6, height: 6)
                Text(verbatim: "\(machine.chip.replacingOccurrences(of: "Apple ", with: "")) · \(Format.bytes(machine.totalMemory, fractionDigits: 0))")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, 4)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            if let snapshot = context.store.snapshot {
                Text(L("%ld processes · sampled in %ld ms", snapshot.processCount, Int(snapshot.sampleDuration * 1000)))
            }
            Spacer()
            Text(verbatim: "⌥⌘N")
                .font(.system(size: 10, design: .monospaced))
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.08)))
            Text(L("open/close"))
            let update = UpdateCenter.shared.availableVersion
            IconButton(symbol: "gearshape", help: update.map { L("Update to %@…", $0) } ?? L("Settings…")) {
                state.openSettings(page: update == nil ? nil : "updates")
            }
            .overlay(alignment: .topTrailing) {
                if update != nil {
                    Circle().fill(Theme.purple).frame(width: 7, height: 7).offset(x: 1, y: -1).allowsHitTesting(false)
                }
            }
            .padding(.leading, 4)
        }
        .font(.system(size: 10.5))
        .foregroundStyle(Theme.faint)
        .padding(.horizontal, 4)
        .padding(.top, 6)
        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 0.5) }
    }
}

/// Tabs between the modules of the selected rail slot (e.g. Health | Dev).
private struct GroupTabBar: View {
    let context: ModuleContext
    @Namespace private var namespace

    var body: some View {
        let state = context.state
        let selectedID = state.selectedModuleID
        HStack(spacing: 2) {
            ForEach(state.selectedGroup, id: \.id) { module in
                let selected = module.id == selectedID
                let badge = module.gauges(context).first?.badge
                Button {
                    state.selectedModuleID = module.id
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: module.symbol).font(.system(size: 11, weight: .semibold))
                        Text(module.tabTitle).font(.system(size: 12, weight: .medium)).lineLimit(1)
                        if let badge, badge > 0 {
                            Text(verbatim: "\(badge)")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 4)
                                .background(RoundedRectangle(cornerRadius: 5).fill(Theme.orange))
                        }
                    }
                    .foregroundStyle(selected ? Theme.text : Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(Color.white.opacity(0.14))
                                .matchedGeometryEffect(id: "group-tab", in: namespace)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card))
        .animation(Motion.tab, value: selectedID) // only the pill slides
    }
}
