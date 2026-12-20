import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

private nonisolated struct TaskExportFile: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { file in file.data }
    }
}

struct TaskExportSection: View {
    let viewModel: ProfileViewModel
    @State private var confirming = false
    @State private var preparing = false
    @State private var saving = false
    @State private var file: TaskExportFile?
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.hierarchy.spacing.related) {
            ProfileFlatSection(title: "导出") {
                Button {
                    message = nil
                    confirming = true
                } label: {
                    ProfileFlatValueRow(title: preparing ? "正在整理任务…" : "导出任务数据",
                                        value: "JSON", icon: .export, trailingSymbol: "")
                }
                .buttonStyle(.plain)
                .disabled(preparing || saving || viewModel.exportSpaceID == nil)
                .accessibilityIdentifier("together.settings.export")
            }

            Text("包含本机的待办、定期任务、备注、子任务、完成记录、归档和履历。不含截图和个人资料。文件仅供查阅，无法导回一二。")
                .fixedSize(horizontal: false, vertical: true)
            if let message { Text(message) }
        }
        .font(AppTheme.typography.hierarchy(.supporting))
        .foregroundStyle(AppTheme.colors.profileAccent)
        .alert("导出任务数据？", isPresented: $confirming) {
            Button("取消", role: .cancel) {}
            Button("继续导出") { preparing = true }
        } message: {
            Text("JSON 文件未经加密，可能含有私密的任务标题和备注。请保存到可信的位置。")
        }
        .task(id: preparing) {
            guard preparing else { return }
            defer { preparing = false }
            do {
                file = TaskExportFile(data: try await viewModel.exportTaskData())
                saving = true
            } catch is CancellationError {
                return
            } catch {
                message = "无法生成文件，请稍后重试。"
            }
        }
        .fileExporter(isPresented: $saving, item: file, contentTypes: [.json],
                      defaultFilename: "一二任务-\(Date.now.formatted(.iso8601.year().month().day()))") { result in
            file = nil
            switch result {
            case .success: message = "任务数据已导出。"
            case .failure: message = "文件未能保存，请重试。"
            }
        } onCancellation: {
            file = nil
        }
        .onChange(of: viewModel.exportSpaceID) {
            confirming = false
            preparing = false
            saving = false
            file = nil
            message = nil
        }
    }
}
