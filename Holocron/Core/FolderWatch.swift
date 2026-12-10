import Foundation
import CoreServices

/// Watches the class folder and the school folder for changed table files, whichever program changed
/// them: iCloud bringing a colleague's edit, Finder, a script or an AI assistant. When one changes,
/// `onChange` runs on the main queue, once, after the folder has been quiet for `delay` seconds.
///
/// It only says that something changed. It never reads or writes a file itself: the app decides
/// whether it is safe to read the files again (`AppModel.folderChanged`).
///
/// Apple's NSFilePresenter is not used for this because it only hears about programs that coordinate
/// their writes, and scripts and AI assistants do not. File system events see every write.
final class FolderWatch {
    let roots: [URL]
    private let delay: TimeInterval
    private let onChange: () -> Void
    private var stream: FSEventStreamRef?
    private var waiting: DispatchWorkItem?
    private var stopped = false
    private let queue = DispatchQueue(label: "Holocron.FolderWatch")

    /// What the event callback needs. Kept apart from the watcher and retained by the stream itself,
    /// so a callback still running on the event queue never touches a watcher that has gone.
    private final class Box {
        let folders: Set<String>
        let names: Set<String>
        weak var watch: FolderWatch?
        init(folders: Set<String>, names: Set<String>) { self.folders = folders; self.names = names }
    }

    /// `fileNames` are the plain names to care about, such as "lessons.csv". Files in subfolders
    /// (photos, work, recordings) and files with other names are ignored.
    init(roots: [URL], fileNames: Set<String>, delay: TimeInterval = 1.0, onChange: @escaping () -> Void) {
        self.roots = roots
        self.delay = delay
        self.onChange = onChange
        let box = Box(folders: Set(roots.map(FolderWatch.realPath)), names: fileNames)
        box.watch = self
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passRetained(box).toOpaque(),
            retain: nil,
            release: { info in if let info { Unmanaged<Box>.fromOpaque(info).release() } },
            copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
            guard let info else { return }
            let box = Unmanaged<Box>.fromOpaque(info).takeUnretainedValue()
            guard let list = unsafeBitCast(paths, to: NSArray.self) as? [String] else { return }
            // When macOS drops or merges events it names only the folder, so count that as a change.
            let rescan = FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagUserDropped | kFSEventStreamEventFlagKernelDropped)
            let lost = (0..<count).contains { flags[$0] & rescan != 0 }
            let hit = lost || list.prefix(count).contains { p in
                let u = URL(fileURLWithPath: p)
                return box.names.contains(u.lastPathComponent)
                    && box.folders.contains(FolderWatch.realPath(u.deletingLastPathComponent()))
            }
            guard hit else { return }
            DispatchQueue.main.async { [weak watch = box.watch] in watch?.changed() }
        }
        let flags = UInt32(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer)
        stream = FSEventStreamCreate(kCFAllocatorDefault, callback, &context,
                                     roots.map { $0.path } as CFArray,
                                     FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.3, flags)
        if let stream {
            FSEventStreamSetDispatchQueue(stream, queue)
            if !FSEventStreamStart(stream) { stop() }
        } else {
            // The stream was never made, so its release callback will not run.
            Unmanaged<Box>.fromOpaque(context.info!).release()
        }
    }

    /// True when the folders are being watched.
    var isRunning: Bool { stream != nil && !stopped }

    /// Waits for the folder to go quiet, then reports once.
    private func changed() {
        guard !stopped else { return }
        waiting?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self, !self.stopped else { return }
            self.onChange()
        }
        waiting = w
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: w)
    }

    /// Stops watching. Call from the main queue.
    func stop() {
        stopped = true
        waiting?.cancel()
        waiting = nil
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
        stream = nil
    }

    deinit { stop() }

    /// The folder's path with links resolved, as file system events report it (/private/var, not /var).
    static func realPath(_ u: URL) -> String {
        // Folder names are not case sensitive on a Mac, so compare without case.
        u.standardizedFileURL.resolvingSymlinksInPath().path.lowercased()
    }
}
