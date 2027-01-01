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
    @State private var inAlbum = false
    @State private var showNewAlbum = false
    @State private var newAlbumName = ""
    @State private var albumToDelete: Album?
    @State private var lockedAlbum: Album?
    @State private var albumPinInput = ""
    @State private var albumPinError = ""
    @State private var pinAlbum: Album?
    @State private var newPinInput = ""

    var body: some View {
        if lock.isUnlocked {
            vaultView
        } else {
            lockView
        }
    }

    private var lockView: some View {
        ZStack {
            LinearGradient(colors: [Color.orange.opacity(0.85), Color.pink.opacity(0.75), Color.purple.opacity(0.8)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            VStack(spacing: 22) {
                Spacer()
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(.white)
                    .shadow(radius: 8)
                Text("杨又泡馍").font(.largeTitle.bold()).foregroundStyle(.white)
                Text(lock.hasPIN ? "输入密码打开" : "第一次用，先设一个密码")
                    .foregroundStyle(.white.opacity(0.9))
                SecureField("密码（至少4位）", text: $pinInput)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.title2)
                    .padding()
                    .background(.white.opacity(0.92))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal, 44)
                if !pinError.isEmpty {
                    Text(pinError).foregroundStyle(.white).font(.footnote.bold())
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
                .tint(.white)
                .foregroundStyle(.orange)
                .controlSize(.large)
                if lock.hasPIN {
                    Button {
                        lock.unlockWithFaceID()
                    } label: {
                        Label("用面容 ID 打开", systemImage: "faceid")
                            .foregroundStyle(.white)
                    }
                }
                Spacer()
            }
        }
        .onAppear { if lock.hasPIN { lock.unlockWithFaceID() } }
    }

    private var vaultView: some View {
        NavigationStack {
            Group {
                if inAlbum {
                    albumGrid
                } else {
                    albumList
                }
            }
            .navigationTitle(inAlbum ? (store.currentAlbum ?? "未分类") : "杨又泡馍")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if inAlbum {
                        Button {
                            inAlbum = false
                            store.openAlbum(nil)
                        } label: {
                            Label("相册", systemImage: "chevron.left")
                        }
                    } else {
                        Button { lock.lockNow() } label: {
                            Label("锁上", systemImage: "lock.fill")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if inAlbum {
                        PhotosPicker(selection: $pickerItems, matching: .any(of: [.images, .videos])) {
                            Image(systemName: "plus.circle.fill").font(.title2)
                        }
                    } else {
                        Button { showNewAlbum = true } label: {
                            Label("新建相册", systemImage: "folder.badge.plus")
                        }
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
                    store.reload()
                }
            }
            .sheet(item: $selected) { item in
                DetailView(item: item, albums: store.albums,
                           onDelete: { store.delete(item); selected = nil },
                           onMove: { album in store.move(item, to: album); selected = nil })
            }
            .alert("新建相册", isPresented: $showNewAlbum) {
                TextField("相册名字", text: $newAlbumName)
                Button("创建") {
                    store.createAlbum(name: newAlbumName)
                    newAlbumName = ""
                }
                Button("取消", role: .cancel) { newAlbumName = "" }
            }
            .alert("输入相册密码", isPresented: Binding(get: { lockedAlbum != nil },
                                                     set: { if !$0 { lockedAlbum = nil } })) {
                SecureField("密码", text: $albumPinInput).keyboardType(.numberPad)
                Button("打开") {
                    if let album = lockedAlbum {
                        if lock.checkAlbumPIN(album.id, pin: albumPinInput) {
                            store.openAlbum(album.id)
                            inAlbum = true
                            lockedAlbum = nil
                        } else {
                            albumPinError = "密码不对"
                        }
                    }
                }
                Button("面容 ID") {
                    if let album = lockedAlbum {
                        lock.faceID { ok in
                            if ok {
                                store.openAlbum(album.id)
                                inAlbum = true
                                lockedAlbum = nil
                            }
                        }
                    }
                }
                Button("取消", role: .cancel) { lockedAlbum = nil }
            } message: {
                Text(albumPinError.isEmpty ? "「\(lockedAlbum?.name ?? "")」已上锁" : albumPinError)
            }
            .alert("设置相册密码", isPresented: Binding(get: { pinAlbum != nil },
                                                     set: { if !$0 { pinAlbum = nil } })) {
                SecureField("新密码（至少4位）", text: $newPinInput).keyboardType(.numberPad)
                Button("保存") {
                    if let album = pinAlbum, newPinInput.count >= 4 {
                        lock.setAlbumPIN(album.id, pin: newPinInput)
                        store.reloadAlbums()
                    }
                    pinAlbum = nil
                }
                Button("取消", role: .cancel) { pinAlbum = nil }
            } message: {
                Text("给「\(pinAlbum?.name ?? "")」设密码，打开时输密码或用面容 ID")
            }
            .confirmationDialog("删除相册「\(albumToDelete?.name ?? "")」？里面的照片视频会一起删掉",
                                isPresented: Binding(get: { albumToDelete != nil },
                                                     set: { if !$0 { albumToDelete = nil } })) {
                Button("删除相册", role: .destructive) {
                    if let album = albumToDelete { store.deleteAlbum(album) }
                    albumToDelete = nil
                }
                Button("取消", role: .cancel) { albumToDelete = nil }
            }
        }
    }

    private var albumList: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 18) {
                ForEach(store.albums) { album in
                    Button {
                        if !album.id.isEmpty && lock.albumHasPIN(album.id) {
                            lockedAlbum = album
                            albumPinInput = ""
                            albumPinError = ""
                        } else {
                            store.openAlbum(album.id.isEmpty ? nil : album.id)
                            inAlbum = true
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            ZStack {
                                if let cover = album.cover {
                                    Image(uiImage: cover)
                                        .resizable().scaledToFill()
                                } else {
                                    LinearGradient(colors: [.orange.opacity(0.7), .pink.opacity(0.6)],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                                    Image(systemName: "photo.stack")
                                        .font(.system(size: 36)).foregroundStyle(.white)
                                }
                            }
                            .frame(height: 150)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            HStack(spacing: 4) {
                                Text(album.name).font(.headline).foregroundStyle(.primary)
                                if !album.id.isEmpty && lock.albumHasPIN(album.id) {
                                    Image(systemName: "lock.fill").font(.caption).foregroundStyle(.orange)
                                }
                            }
                            Text("\(album.count) 项").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if !album.id.isEmpty {
                            Button { pinAlbum = album; newPinInput = "" } label: {
                                Label(lock.albumHasPIN(album.id) ? "改相册密码" : "给相册设密码", systemImage: "lock")
                            }
                            if lock.albumHasPIN(album.id) {
                                Button { lock.removeAlbumPIN(album.id); store.reloadAlbums() } label: {
                                    Label("取消相册密码", systemImage: "lock.open")
                                }
                            }
                            Button(role: .destructive) { albumToDelete = album } label: {
                                Label("删除相册", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .padding(16)
            Text("点右上角新建相册，长按相册可以删除")
                .font(.footnote).foregroundStyle(.secondary)
                .padding(.bottom, 20)
        }
    }

    private var albumGrid: some View {
        Group {
            if store.items.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 56)).foregroundStyle(.secondary)
                    Text("这个相册是空的").font(.headline)
                    Text("点右上角 + ，选照片或视频存进来\n存好后记得删掉图库里的原件")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 3), GridItem(.flexible(), spacing: 3), GridItem(.flexible(), spacing: 3)], spacing: 3) {
                        ForEach(store.items) { item in
                            Button { selected = item } label: {
                                ZStack(alignment: .bottomTrailing) {
                                    if let thumb = item.thumbnail {
                                        Image(uiImage: thumb)
                                            .resizable().scaledToFill()
                                            .frame(height: 125).clipped()
                                    } else {
                                        Color.gray.frame(height: 125)
                                    }
                                    if item.isVideo {
                                        Image(systemName: "play.circle.fill")
                                            .foregroundStyle(.white)
                                            .shadow(radius: 3)
                                            .padding(6)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Menu {
                                    ForEach(store.albums) { album in
                                        Button(album.name) {
                                            store.move(item, to: album.id.isEmpty ? nil : album.id)
                                        }
                                    }
                                } label: {
                                    Label("移到相册", systemImage: "folder")
                                }
                                Button(role: .destructive) { store.delete(item) } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .padding(3)
                }
            }
        }
    }
}

struct DetailView: View {
    let item: VaultItem
    let albums: [Album]
    let onDelete: () -> Void
    let onMove: (String?) -> Void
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
                        Menu {
                            ForEach(albums) { album in
                                Button(album.name) { onMove(album.id.isEmpty ? nil : album.id) }
                            }
                        } label: {
                            Image(systemName: "folder")
                        }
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
