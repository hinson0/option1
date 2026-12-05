import Foundation

public enum InstallEligibility: Equatable, Sendable {
    case eligible(appBundleURL: URL)
    case ineligible(reason: String)
}

public enum UpdateInstallerPlan {
    public static let expectedBundleIdentifier = "com.option1.app"
    public static let defaultCheckInterval: TimeInterval = 4 * 60 * 60

    public static func checkEligibility(
        bundleURL: URL,
        isWritable: (String) -> Bool = { FileManager.default.isWritableFile(atPath: $0) }
    ) -> InstallEligibility {
        let normalized = bundleURL.standardizedFileURL
        guard normalized.pathExtension.lowercased() == "app" else {
            return .ineligible(reason: "当前为开发或非 .app 运行模式，暂不支持应用内自动替换")
        }

        let path = normalized.path
        if path.contains("/AppTranslocation/") {
            return .ineligible(reason: "当前应用处于 macOS 隔离只读路径，请先拖入「应用程序」目录后重试")
        }

        let parentPath = normalized.deletingLastPathComponent().path
        guard isWritable(path), isWritable(parentPath) else {
            return .ineligible(reason: "当前应用所在目录不可写，请先拖入「应用程序」目录或前往 GitHub 手动更新")
        }

        return .eligible(appBundleURL: normalized)
    }

    public static func shouldPerformAutomaticCheck(
        autoCheckEnabled: Bool,
        lastCheckDate: Date?,
        lastAttemptDate: Date? = nil,
        now: Date = Date(),
        interval: TimeInterval = defaultCheckInterval
    ) -> Bool {
        guard autoCheckEnabled else { return false }
        guard let latest = [lastCheckDate, lastAttemptDate].compactMap({ $0 }).max() else { return true }
        return now.timeIntervalSince(latest) >= interval
    }

    public static func backupBundleURL(for targetAppURL: URL, uniqueID: String = UUID().uuidString) -> URL {
        targetAppURL
            .deletingLastPathComponent()
            .appendingPathComponent(".option1-update-backup-\(uniqueID).app", isDirectory: true)
    }

    /// Parameterized POSIX shell swap script:
    /// $1 = old PID (or "0" to skip waiting)
    /// $2 = target .app path
    /// $3 = staged new .app path
    /// $4 = same-volume backup .app path
    /// $5 = temporary staging work directory to clean up
    /// $6 = relaunch flag ("1" to relaunch via /usr/bin/open, "0" for dry/test runs)
    public static let swapScript = #"""
#!/bin/sh
set -eu
trap '' HUP

OLD_PID="$1"
TARGET_APP="$2"
STAGED_APP="$3"
BACKUP_APP="$4"
WORK_DIR="$5"
RELAUNCH="${6:-1}"

if [ -n "$OLD_PID" ] && [ "$OLD_PID" != "0" ]; then
  COUNT=0
  while kill -0 "$OLD_PID" 2>/dev/null; do
    COUNT=$((COUNT + 1))
    if [ "$COUNT" -ge 100 ]; then
      exit 1
    fi
    sleep 0.1
  done
fi

rm -rf "$BACKUP_APP"
mv "$TARGET_APP" "$BACKUP_APP"
if ! mv "$STAGED_APP" "$TARGET_APP"; then
  mv "$BACKUP_APP" "$TARGET_APP" 2>/dev/null || true
  exit 1
fi

rm -rf "$BACKUP_APP" "$WORK_DIR"

if [ "$RELAUNCH" = "1" ]; then
  /usr/bin/open "$TARGET_APP" >/dev/null 2>&1 || true
fi
"""#
}
