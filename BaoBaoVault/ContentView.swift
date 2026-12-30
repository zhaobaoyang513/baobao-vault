import SwiftUI
import PhotosUI
import AVKit
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var lock: LockManager
    @StateObject private var store = VaultStore()
    @State private var pinInput = ""
    @State private var pinError = ""
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var selected: VaultItem?

    var body: some View {
        if lock.isUnlocked {
            vaultView
        } else {
            lockView
        }
    }

    private var lockView: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 64))
                .foregroundStyle(.orange)
            Text("宝的保险箱").font(.title.bold())
            Text(lock.hasPIN ? "输入密码打开" : "第一次用，先设一个密码")
                .foregroundStyle(.secondary)
            SecureField("密码（至少4位）", text: $pinInput)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .font(.title2)
                .padding()
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 40)
            if !pinError.isEmpty {
                Text(pinError).foregroundStyle(.red).font(.footnote)
            }
            Button(lock.hasPIN ? "打开" : "设好密码并进入") {
                if lock.hasPIN {
                    if !lock.checkPIN(pinInput) { pinError = "密码不对，再试一次" }
                } else {
                    if pinInput.count < 4 { pinError = "密码至少4位" }
                    else { lock.setPIN(pinInput) }
                }
                pinInput = ""
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            if lock.hasPIN {
                Button {
                    lock.unlockWithFaceID()
                } label: {
                    Label("用面容 ID 打开", systemImage: "faceid")
                }
            }
            Spacer()
        }
        .onAppear { if lock.hasPIN { lock.unlockWithFaceID() } }
    }

    private var vaultView: some View {
        NavigationStack {
            Group {
                if store.items.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 56)).foregroundStyle(.secondary)
                        Text("保险箱是空的").font(.headline)
                        Text("点右上角 + ，选照片或视频存进来\n存好后记得删掉图库里的原件")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 4) {
                            ForEach(store.items) { item in
                                Button { selected = item } label: {
                                    ZStack(alignment: .bottomTrailing) {
                                        if let thumb = item.thumbnail {
                                            Image(uiImage: thumb)
                                                .resizable().scaledToFill()
                                                .frame(height: 120).clipped()
                                        } else {
                                            Color.gray.frame(height: 120)
                                        }
                                        if item.isVideo {
                                            Image(systemName: "play.circle.fill")
                                                .foregroundStyle(.white)
                                                .padding(6)
                                        }
                                    }
                                }
                                .contextMenu {
                                    Button(role: .destructive) { store.delete(item) } label: {
                                        Label("删除", systemImage: "trash")
                                    }
                                }
                            }
                        }
                        .padding(4)
                    }
                }
            }
            .navigationTitle("宝的保险箱")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { lock.lockNow() } label: {
                        Label("锁上", systemImage: "lock.fill")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    PhotosPicker(selection: $pickerItems, matching: .any(of: [.images, .videos])) {
                        Image(systemName: "plus.circle.fill").font(.title2)
                    }
                }
            }
            .onAppear { store.reload() }
            .onChange(of: pickerItems) { _, newItems in
                Task {
                    for item in newItems {
                        if let data = try? await item.loadTransferable(type: Data.self) {
                            let isVideo = item.supportedContentTypes.contains { $0.conforms(to: .movie) }
                            store.save(data: data, ext: isVideo ? "mov" : "jpg")
                        }
                    }
                    pickerItems = []
                }
            }
            .sheet(item: $selected) { item in
                DetailView(item: item) { store.delete(item); selected = nil }
            }
        }
    }
}

struct DetailView: View {
    let item: VaultItem
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showDeleteConfirm = false

    var body: some View {
        NavigationStack {
            Group {
                if item.isVideo {
                    VideoPlayer(player: AVPlayer(url: item.url))
                } else if let img = UIImage(contentsOfFile: item.url.path) {
                    Image(uiImage: img).resizable().scaledToFit()
                } else {
                    Text("打不开这个文件")
                }
            }
            .background(Color.black)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack {
                        ShareLink(item: item.url) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        Button(role: .destructive) { showDeleteConfirm = true } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
            .confirmationDialog("确定删除？删了就找不回了", isPresented: $showDeleteConfirm) {
                Button("删除", role: .destructive) { onDelete() }
                Button("取消", role: .cancel) {}
            }
        }
    }
}
