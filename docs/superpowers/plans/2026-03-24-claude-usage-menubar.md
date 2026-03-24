# Claude Usage Monitor — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a macOS menu bar app that shows Claude usage quotas from `~/.claude/usage-tracker/rate_limits.json`, with usage history charts, threshold notifications, and cost analysis.

**Architecture:** SwiftUI menu bar app using `MenuBarExtra` (macOS 13+). Reads rate limit data from a local JSON file maintained by Claude Code's statusline hook. Token usage for cost calculation is parsed from session JSONL files. File changes are detected via `DispatchSource` for real-time updates.

**Tech Stack:** Swift 6, SwiftUI, Swift Charts, Foundation (FileManager, Process, DispatchSource), UserNotifications, ServiceManagement

**Spec:** `docs/superpowers/specs/2026-03-24-claude-usage-menubar-design.md`

---

## File Map

```
UsageClaude/
├── Package.swift                         # SPM package definition
├── project.yml                           # xcodegen project config
├── UsageClaude/
│   ├── UsageClaudeApp.swift              # @main, MenuBarExtra
│   ├── Info.plist                         # App metadata, LSUIElement=YES
│   ├── UsageClaude.entitlements           # Sandbox + notifications
│   ├── Models/
│   │   ├── UsageData.swift               # QuotaType, QuotaInfo, RateLimitsData
│   │   └── CostCalculation.swift         # TokenUsageSummary, CostResult, APIPricing
│   ├── Services/
│   │   ├── RateLimitFileService.swift    # Read + watch rate_limits.json
│   │   ├── TokenUsageService.swift       # Parse JSONL files for token counts
│   │   ├── UsageHistoryService.swift     # Record daily snapshots to Application Support
│   │   └── NotificationService.swift     # UNUserNotificationCenter threshold alerts
│   ├── ViewModels/
│   │   └── UsageViewModel.swift          # @Observable, timer, file watcher, state
│   ├── Views/
│   │   ├── MenuBarIcon.swift             # Outline circle + percentage number
│   │   ├── PopoverView.swift             # Main popover container
│   │   ├── QuotaRowView.swift            # Single quota: name, bar, percentage, reset
│   │   ├── UsageChartView.swift          # 7-day bar chart (Swift Charts)
│   │   ├── CostPanelView.swift           # Subscription value + API equivalent
│   │   └── SettingsView.swift            # Settings window
│   └── Utilities/
│       ├── Constants.swift               # Colors, API prices, defaults
│       └── FileWatcher.swift             # DispatchSource wrapper
├── Tests/
│   └── UsageClaudeTests/
│       ├── RateLimitFileServiceTests.swift
│       ├── TokenUsageServiceTests.swift
│       ├── UsageHistoryServiceTests.swift
│       ├── CostCalculationTests.swift
│       └── UsageViewModelTests.swift
├── Scripts/
│   └── statusline-hook.sh               # Updated hook (copied to ~/.claude/usage-tracker/)
```

---

### Task 1: Update Statusline Hook

**Goal:** Add sonnet_only quota and epoch timestamps to rate_limits.json.

**Files:**
- Modify: `~/.claude/usage-tracker/statusline-hook.sh`

- [ ] **Step 1: Back up existing hook**

```bash
cp ~/.claude/usage-tracker/statusline-hook.sh ~/.claude/usage-tracker/statusline-hook.sh.bak
```

- [ ] **Step 2: Update the hook script**

Replace `~/.claude/usage-tracker/statusline-hook.sh` with:

```bash
#!/bin/bash
# Claude Code Statusline Hook
# Extracts rate_limits from statusline JSON and saves for UsageClaude menu bar app

INPUT=$(cat)
OUTFILE="$HOME/.claude/usage-tracker/rate_limits.json"

if ! command -v jq &>/dev/null; then
    echo "ClaudeUsage"
    exit 0
fi

# Extract rate limit data
CS_PCT=$(echo "$INPUT" | jq -r '.rate_limits.five_hour.used_percentage // empty' 2>/dev/null)
ALL_PCT=$(echo "$INPUT" | jq -r '.rate_limits.seven_day.used_percentage // empty' 2>/dev/null)
SONNET_PCT=$(echo "$INPUT" | jq -r '.rate_limits.sonnet_only.used_percentage // empty' 2>/dev/null)
CS_RESET=$(echo "$INPUT" | jq -r '.rate_limits.five_hour.resets_at // empty' 2>/dev/null)
ALL_RESET=$(echo "$INPUT" | jq -r '.rate_limits.seven_day.resets_at // empty' 2>/dev/null)
SONNET_RESET=$(echo "$INPUT" | jq -r '.rate_limits.sonnet_only.resets_at // empty' 2>/dev/null)

if [ -n "$CS_PCT" ]; then
    NOW=$(date +%s)

    # Current session reset (relative)
    if [ -n "$CS_RESET" ]; then
        CS_EPOCH=$CS_RESET
        DIFF=$((CS_RESET - NOW))
        if [ "$DIFF" -lt 0 ]; then DIFF=0; fi
        HOURS=$((DIFF / 3600))
        MINS=$(((DIFF % 3600) / 60))
        CS_RESET_STR="in ${HOURS}h ${MINS}m"
    else
        CS_EPOCH=0
        CS_RESET_STR="unknown"
    fi

    # All models reset (absolute day/time)
    if [ -n "$ALL_RESET" ]; then
        ALL_EPOCH=$ALL_RESET
        ALL_RESET_STR=$(date -r "$ALL_RESET" "+%a %I:%M %p" 2>/dev/null || echo "unknown")
    else
        ALL_EPOCH=0
        ALL_RESET_STR="unknown"
    fi

    # Sonnet only reset — falls back to seven_day if not present
    if [ -z "$SONNET_PCT" ]; then
        SONNET_PCT=$ALL_PCT
    fi
    if [ -n "$SONNET_RESET" ]; then
        SONNET_EPOCH=$SONNET_RESET
        SONNET_RESET_STR=$(date -r "$SONNET_RESET" "+%a %I:%M %p" 2>/dev/null || echo "unknown")
    elif [ -n "$ALL_RESET" ]; then
        SONNET_EPOCH=$ALL_EPOCH
        SONNET_RESET_STR=$ALL_RESET_STR
    else
        SONNET_EPOCH=0
        SONNET_RESET_STR="unknown"
    fi

    cat > "$OUTFILE" << ENDJSON
{
  "current_session": {
    "used_percentage": $CS_PCT,
    "resets_at": "$CS_RESET_STR",
    "resets_at_epoch": $CS_EPOCH
  },
  "all_models": {
    "used_percentage": $ALL_PCT,
    "resets_at": "$ALL_RESET_STR",
    "resets_at_epoch": $ALL_EPOCH
  },
  "sonnet_only": {
    "used_percentage": ${SONNET_PCT:-0},
    "resets_at": "$SONNET_RESET_STR",
    "resets_at_epoch": ${SONNET_EPOCH:-0}
  },
  "updated_at": $NOW
}
ENDJSON
fi

# Output for terminal status line
MODEL=$(echo "$INPUT" | jq -r '.model.display_name // "Claude"' 2>/dev/null)
if [ -n "$CS_PCT" ]; then
    echo "$MODEL | ${CS_PCT}%"
else
    echo "$MODEL"
fi
```

- [ ] **Step 3: Make executable and test**

```bash
chmod +x ~/.claude/usage-tracker/statusline-hook.sh
```

Verify by reading the updated file and checking syntax:
```bash
bash -n ~/.claude/usage-tracker/statusline-hook.sh && echo "Syntax OK"
```

- [ ] **Step 4: Copy hook to project repo for version control**

```bash
mkdir -p Scripts
cp ~/.claude/usage-tracker/statusline-hook.sh Scripts/statusline-hook.sh
```

- [ ] **Step 5: Commit**

```bash
git add Scripts/statusline-hook.sh
git commit -m "feat: update statusline hook with sonnet_only quota and epoch timestamps"
```

---

### Task 2: Xcode Project Setup + App Shell

**Goal:** Create the Xcode project and a minimal running menu bar app with an empty popover.

**Files:**
- Create: `UsageClaude/UsageClaudeApp.swift`
- Create: `UsageClaude/Info.plist`
- Create: `UsageClaude/UsageClaude.entitlements`
- Create: `project.yml` (xcodegen config)

- [ ] **Step 1: Install xcodegen if needed**

```bash
which xcodegen || brew install xcodegen
```

- [ ] **Step 2: Create project.yml**

```yaml
name: UsageClaude
options:
  bundleIdPrefix: com.barisozturk
  deploymentTarget:
    macOS: "13.0"
  xcodeVersion: "16.0"
  createIntermediateGroups: true
settings:
  SWIFT_VERSION: "6.0"
  MACOSX_DEPLOYMENT_TARGET: "13.0"
  ENABLE_USER_SCRIPT_SANDBOXING: false
targets:
  UsageClaude:
    type: application
    platform: macOS
    sources:
      - UsageClaude
    info:
      path: UsageClaude/Info.plist
      properties:
        LSUIElement: true
        CFBundleDisplayName: UsageClaude
        CFBundleShortVersionString: "1.0.0"
        CFBundleVersion: "1"
    entitlements:
      path: UsageClaude/UsageClaude.entitlements
      properties:
        com.apple.security.app-sandbox: false
  UsageClaudeTests:
    type: bundle.unit-test
    platform: macOS
    sources:
      - Tests/UsageClaudeTests
    dependencies:
      - target: UsageClaude
    settings:
      TEST_HOST: "$(BUILT_PRODUCTS_DIR)/UsageClaude.app/Contents/MacOS/UsageClaude"
      BUNDLE_LOADER: "$(TEST_HOST)"
```

- [ ] **Step 3: Create Info.plist**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
```

`LSUIElement = true` hides the app from the Dock (menu bar only).

- [ ] **Step 4: Create entitlements file**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <false/>
</dict>
</plist>
```

Sandbox disabled because we need to read `~/.claude/` files.

- [ ] **Step 5: Create the app entry point**

Create `UsageClaude/UsageClaudeApp.swift`:

```swift
import SwiftUI

@main
struct UsageClaudeApp: App {
    var body: some Scene {
        MenuBarExtra {
            Text("UsageClaude — Loading...")
                .padding()
        } label: {
            Text("--")
                .font(.system(size: 12, weight: .medium, design: .monospaced))
        }
    }
}
```

- [ ] **Step 6: Create test placeholder**

Create `Tests/UsageClaudeTests/PlaceholderTests.swift`:

```swift
import XCTest

final class PlaceholderTests: XCTestCase {
    func testAppLaunches() {
        XCTAssertTrue(true, "Placeholder — project builds")
    }
}
```

- [ ] **Step 7: Generate Xcode project and build**

```bash
xcodegen generate
xcodebuild -project UsageClaude.xcodeproj -scheme UsageClaude -configuration Debug build 2>&1 | tail -5
```

Expected: `BUILD SUCCEEDED`

- [ ] **Step 8: Commit**

```bash
git add project.yml UsageClaude/ Tests/ UsageClaude.xcodeproj/
echo ".DS_Store\nDerivedData/\nbuild/\n*.xcuserdata" >> .gitignore
git add .gitignore
git commit -m "feat: scaffold Xcode project with MenuBarExtra shell"
```

---

### Task 3: Data Models + Constants

**Goal:** Define all data types and app-wide constants.

**Files:**
- Create: `UsageClaude/Models/UsageData.swift`
- Create: `UsageClaude/Models/CostCalculation.swift`
- Create: `UsageClaude/Utilities/Constants.swift`
- Create: `Tests/UsageClaudeTests/CostCalculationTests.swift`

- [ ] **Step 1: Write cost calculation tests**

Create `Tests/UsageClaudeTests/CostCalculationTests.swift`:

```swift
import XCTest
@testable import UsageClaude

final class CostCalculationTests: XCTestCase {

    func testSubscriptionValueCalculation() {
        let result = CostCalculator.subscriptionValue(
            usedPercentage: 50,
            monthlyPrice: 100.0
        )
        XCTAssertEqual(result.usedValue, 50.0, accuracy: 0.01)
        XCTAssertEqual(result.totalValue, 100.0, accuracy: 0.01)
    }

    func testAPIEquivalentCost_OpusOnly() {
        let summary = TokenUsageSummary(
            opusInputTokens: 1_000_000,
            opusOutputTokens: 100_000,
            opusCacheReadTokens: 0,
            opusCacheCreationTokens: 0,
            sonnetInputTokens: 0,
            sonnetOutputTokens: 0,
            sonnetCacheReadTokens: 0,
            sonnetCacheCreationTokens: 0
        )
        let cost = CostCalculator.apiEquivalentCost(summary: summary)
        // Opus: $15/M input + $75/M output
        // 1M * 15/1M + 0.1M * 75/1M = 15 + 7.5 = 22.5
        XCTAssertEqual(cost, 22.5, accuracy: 0.01)
    }

    func testAPIEquivalentCost_WithCache() {
        let summary = TokenUsageSummary(
            opusInputTokens: 0,
            opusOutputTokens: 0,
            opusCacheReadTokens: 1_000_000,
            opusCacheCreationTokens: 1_000_000,
            sonnetInputTokens: 0,
            sonnetOutputTokens: 0,
            sonnetCacheReadTokens: 0,
            sonnetCacheCreationTokens: 0
        )
        let cost = CostCalculator.apiEquivalentCost(summary: summary)
        // Cache read: $15/M * 0.1 = $1.5/M -> 1M * 1.5 = 1.5
        // Cache creation: $15/M * 1.25 = $18.75/M -> 1M * 18.75 = 18.75
        XCTAssertEqual(cost, 20.25, accuracy: 0.01)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
xcodebuild test -project UsageClaude.xcodeproj -scheme UsageClaudeTests -configuration Debug 2>&1 | grep -E "Test|error|FAIL"
```

Expected: compilation errors (types not defined yet).

- [ ] **Step 3: Create UsageData.swift**

```swift
import Foundation

enum QuotaType: String, CaseIterable, Codable {
    case currentSession = "current_session"
    case allModels = "all_models"
    case sonnetOnly = "sonnet_only"

    var displayName: String {
        switch self {
        case .currentSession: return "Current Session"
        case .allModels: return "All Models"
        case .sonnetOnly: return "Sonnet Only"
        }
    }

    var label: String {
        switch self {
        case .currentSession: return "5-hour"
        case .allModels: return "Weekly"
        case .sonnetOnly: return "Weekly"
        }
    }
}

struct QuotaInfo: Codable, Equatable {
    let usedPercentage: Int
    let resetsAt: String
    let resetsAtEpoch: TimeInterval

    enum CodingKeys: String, CodingKey {
        case usedPercentage = "used_percentage"
        case resetsAt = "resets_at"
        case resetsAtEpoch = "resets_at_epoch"
    }

    var resetDate: Date? {
        guard resetsAtEpoch > 0 else { return nil }
        return Date(timeIntervalSince1970: resetsAtEpoch)
    }
}

struct RateLimitsData: Codable, Equatable {
    let currentSession: QuotaInfo
    let allModels: QuotaInfo
    let sonnetOnly: QuotaInfo
    let updatedAt: TimeInterval?

    enum CodingKeys: String, CodingKey {
        case currentSession = "current_session"
        case allModels = "all_models"
        case sonnetOnly = "sonnet_only"
        case updatedAt = "updated_at"
    }

    func quota(for type: QuotaType) -> QuotaInfo {
        switch type {
        case .currentSession: return currentSession
        case .allModels: return allModels
        case .sonnetOnly: return sonnetOnly
        }
    }

    var lastUpdated: Date? {
        guard let ts = updatedAt, ts > 0 else { return nil }
        return Date(timeIntervalSince1970: ts)
    }
}

struct DailyUsageSnapshot: Codable {
    let date: String
    let currentSession: Int
    let allModels: Int
    let sonnetOnly: Int

    enum CodingKeys: String, CodingKey {
        case date
        case currentSession = "current_session"
        case allModels = "all_models"
        case sonnetOnly = "sonnet_only"
    }
}
```

- [ ] **Step 4: Create CostCalculation.swift**

```swift
import Foundation

struct TokenUsageSummary {
    var opusInputTokens: Int = 0
    var opusOutputTokens: Int = 0
    var opusCacheReadTokens: Int = 0
    var opusCacheCreationTokens: Int = 0
    var sonnetInputTokens: Int = 0
    var sonnetOutputTokens: Int = 0
    var sonnetCacheReadTokens: Int = 0
    var sonnetCacheCreationTokens: Int = 0

    var totalTokens: Int {
        opusInputTokens + opusOutputTokens + opusCacheReadTokens + opusCacheCreationTokens +
        sonnetInputTokens + sonnetOutputTokens + sonnetCacheReadTokens + sonnetCacheCreationTokens
    }
}

struct SubscriptionValue {
    let usedValue: Double
    let totalValue: Double
    let remainingDays: Int
    let remainingValue: Double
}

enum CostCalculator {
    // Per-million-token pricing
    static let opusInputPrice: Double = 15.0
    static let opusOutputPrice: Double = 75.0
    static let sonnetInputPrice: Double = 3.0
    static let sonnetOutputPrice: Double = 15.0
    static let cacheReadDiscount: Double = 0.10   // 90% discount → pay 10%
    static let cacheCreationMarkup: Double = 1.25  // 25% extra

    static func subscriptionValue(
        usedPercentage: Int,
        monthlyPrice: Double
    ) -> SubscriptionValue {
        let pct = Double(usedPercentage) / 100.0
        let usedValue = pct * monthlyPrice

        let calendar = Calendar.current
        let now = Date()
        let range = calendar.range(of: .day, in: .month, for: now)!
        let totalDays = range.count
        let currentDay = calendar.component(.day, from: now)
        let remainingDays = totalDays - currentDay
        let dailyRate = monthlyPrice / Double(totalDays)
        let remainingValue = dailyRate * Double(remainingDays)

        return SubscriptionValue(
            usedValue: usedValue,
            totalValue: monthlyPrice,
            remainingDays: remainingDays,
            remainingValue: remainingValue
        )
    }

    static func apiEquivalentCost(summary: TokenUsageSummary) -> Double {
        let opusInput = Double(summary.opusInputTokens) * opusInputPrice / 1_000_000
        let opusOutput = Double(summary.opusOutputTokens) * opusOutputPrice / 1_000_000
        let opusCacheRead = Double(summary.opusCacheReadTokens) * opusInputPrice * cacheReadDiscount / 1_000_000
        let opusCacheCreate = Double(summary.opusCacheCreationTokens) * opusInputPrice * cacheCreationMarkup / 1_000_000

        let sonnetInput = Double(summary.sonnetInputTokens) * sonnetInputPrice / 1_000_000
        let sonnetOutput = Double(summary.sonnetOutputTokens) * sonnetOutputPrice / 1_000_000
        let sonnetCacheRead = Double(summary.sonnetCacheReadTokens) * sonnetInputPrice * cacheReadDiscount / 1_000_000
        let sonnetCacheCreate = Double(summary.sonnetCacheCreationTokens) * sonnetInputPrice * cacheCreationMarkup / 1_000_000

        return opusInput + opusOutput + opusCacheRead + opusCacheCreate +
               sonnetInput + sonnetOutput + sonnetCacheRead + sonnetCacheCreate
    }
}
```

- [ ] **Step 5: Create Constants.swift**

```swift
import SwiftUI

enum AppConstants {
    static let rateLimitsPath = "\(NSHomeDirectory())/.claude/usage-tracker/rate_limits.json"
    static let claudeProjectsPath = "\(NSHomeDirectory())/.claude/projects"
    static let historyDirectoryPath = "\(NSHomeDirectory())/Library/Application Support/UsageClaude"
    static let historyFilePath = "\(historyDirectoryPath)/usage_history.json"

    static let defaultRefreshInterval: TimeInterval = 300 // 5 minutes
    static let warningThreshold: Int = 80
    static let criticalThreshold: Int = 95
    static let maxHistoryDays: Int = 30

    static let defaultMonthlyPrice: Double = 100.0

    enum Colors {
        static let claudeBlue = Color(red: 0.42, green: 0.54, blue: 0.93)  // #6b8aed
        static let green = Color(red: 0.29, green: 0.87, blue: 0.50)       // #4ade80
        static let yellow = Color(red: 0.98, green: 0.80, blue: 0.08)      // #facc15
        static let red = Color(red: 0.97, green: 0.44, blue: 0.44)         // #f87171
        static let amber = Color(red: 0.83, green: 0.65, blue: 0.45)       // #d4a574
        static let secondaryText = Color(red: 0.53, green: 0.53, blue: 0.53) // #888888

        static func forPercentage(_ pct: Int) -> Color {
            if pct >= 80 { return red }
            if pct >= 50 { return yellow }
            return green
        }
    }
}

// UserDefaults keys
enum SettingsKeys {
    static let selectedQuota = "selectedQuota"
    static let monthlyPrice = "monthlyPrice"
    static let alertsEnabled = "alertsEnabled"
    static let warningThreshold = "warningThreshold"
    static let criticalThreshold = "criticalThreshold"
    static let refreshInterval = "refreshInterval"
    static let launchAtLogin = "launchAtLogin"
}
```

- [ ] **Step 6: Run tests**

```bash
xcodegen generate && xcodebuild test -project UsageClaude.xcodeproj -scheme UsageClaudeTests -configuration Debug 2>&1 | grep -E "Test|PASS|FAIL"
```

Expected: All 3 tests PASS.

- [ ] **Step 7: Commit**

```bash
git add UsageClaude/Models/ UsageClaude/Utilities/Constants.swift Tests/UsageClaudeTests/CostCalculationTests.swift
git commit -m "feat: add data models, cost calculator, and constants"
```

---

### Task 4: FileWatcher Utility

**Goal:** Create a reusable DispatchSource-based file watcher.

**Files:**
- Create: `UsageClaude/Utilities/FileWatcher.swift`

- [ ] **Step 1: Create FileWatcher.swift**

```swift
import Foundation

final class FileWatcher {
    private var source: DispatchSourceFileSystemObject?
    private let path: String
    private let onChange: () -> Void

    init(path: String, onChange: @escaping () -> Void) {
        self.path = path
        self.onChange = onChange
    }

    func start() {
        stop()

        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete],
            queue: .main
        )

        source.setEventHandler { [weak self] in
            self?.onChange()
        }

        source.setCancelHandler {
            close(fd)
        }

        self.source = source
        source.resume()
    }

    func stop() {
        source?.cancel()
        source = nil
    }

    deinit {
        stop()
    }
}
```

- [ ] **Step 2: Build to verify compilation**

```bash
xcodegen generate && xcodebuild -project UsageClaude.xcodeproj -scheme UsageClaude -configuration Debug build 2>&1 | tail -3
```

Expected: `BUILD SUCCEEDED`

- [ ] **Step 3: Commit**

```bash
git add UsageClaude/Utilities/FileWatcher.swift
git commit -m "feat: add DispatchSource-based file watcher utility"
```

---

### Task 5: RateLimitFileService

**Goal:** Service that reads and watches `rate_limits.json`.

**Files:**
- Create: `UsageClaude/Services/RateLimitFileService.swift`
- Create: `Tests/UsageClaudeTests/RateLimitFileServiceTests.swift`

- [ ] **Step 1: Write tests**

Create `Tests/UsageClaudeTests/RateLimitFileServiceTests.swift`:

```swift
import XCTest
@testable import UsageClaude

final class RateLimitFileServiceTests: XCTestCase {

    func testParseValidJSON() throws {
        let json = """
        {
          "current_session": {
            "used_percentage": 42,
            "resets_at": "in 2h 30m",
            "resets_at_epoch": 1711310400
          },
          "all_models": {
            "used_percentage": 25,
            "resets_at": "Wed 3:00 PM",
            "resets_at_epoch": 1711540800
          },
          "sonnet_only": {
            "used_percentage": 14,
            "resets_at": "Wed 3:00 PM",
            "resets_at_epoch": 1711540800
          },
          "updated_at": 1711296541
        }
        """.data(using: .utf8)!

        let data = try RateLimitFileService.parse(data: json)
        XCTAssertEqual(data.currentSession.usedPercentage, 42)
        XCTAssertEqual(data.allModels.usedPercentage, 25)
        XCTAssertEqual(data.sonnetOnly.usedPercentage, 14)
        XCTAssertEqual(data.currentSession.resetsAt, "in 2h 30m")
    }

    func testParseInvalidJSON() {
        let json = "not json".data(using: .utf8)!
        XCTAssertThrowsError(try RateLimitFileService.parse(data: json))
    }

    func testParseLegacyFormat_NoSonnet() throws {
        // Old hook format without sonnet_only
        let json = """
        {
          "current_session": {
            "used_percentage": 19,
            "resets_at": "in 3h 52m"
          },
          "all_models": {
            "used_percentage": 23,
            "resets_at": "Wed 3:00 PM"
          }
        }
        """.data(using: .utf8)!

        let data = try RateLimitFileService.parse(data: json)
        XCTAssertEqual(data.currentSession.usedPercentage, 19)
        XCTAssertEqual(data.allModels.usedPercentage, 23)
        // sonnet_only should fall back to all_models
        XCTAssertEqual(data.sonnetOnly.usedPercentage, 23)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
xcodegen generate && xcodebuild test -project UsageClaude.xcodeproj -scheme UsageClaudeTests 2>&1 | grep -E "error|FAIL"
```

Expected: Compilation error — `RateLimitFileService` not defined.

- [ ] **Step 3: Implement RateLimitFileService.swift**

```swift
import Foundation

final class RateLimitFileService {
    private var fileWatcher: FileWatcher?
    private let filePath: String

    var onUpdate: ((RateLimitsData) -> Void)?

    init(filePath: String = AppConstants.rateLimitsPath) {
        self.filePath = filePath
    }

    func start() {
        // Initial read
        if let data = readFile() {
            onUpdate?(data)
        }

        // Watch for changes
        fileWatcher = FileWatcher(path: filePath) { [weak self] in
            if let data = self?.readFile() {
                self?.onUpdate?(data)
            }
        }
        fileWatcher?.start()
    }

    func stop() {
        fileWatcher?.stop()
        fileWatcher = nil
    }

    func readFile() -> RateLimitsData? {
        guard let data = FileManager.default.contents(atPath: filePath) else {
            return nil
        }
        return try? Self.parse(data: data)
    }

    static func parse(data: Data) throws -> RateLimitsData {
        let decoder = JSONDecoder()

        // Try full format first (with sonnet_only)
        if let result = try? decoder.decode(RateLimitsData.self, from: data) {
            return result
        }

        // Fall back to legacy format (no sonnet_only, no epochs)
        let legacy = try decoder.decode(LegacyRateLimitsData.self, from: data)
        return legacy.toRateLimitsData()
    }
}

// Legacy format support (before hook update)
private struct LegacyQuotaInfo: Codable {
    let usedPercentage: Int
    let resetsAt: String

    enum CodingKeys: String, CodingKey {
        case usedPercentage = "used_percentage"
        case resetsAt = "resets_at"
    }

    func toQuotaInfo() -> QuotaInfo {
        QuotaInfo(usedPercentage: usedPercentage, resetsAt: resetsAt, resetsAtEpoch: 0)
    }
}

private struct LegacyRateLimitsData: Codable {
    let currentSession: LegacyQuotaInfo
    let allModels: LegacyQuotaInfo

    enum CodingKeys: String, CodingKey {
        case currentSession = "current_session"
        case allModels = "all_models"
    }

    func toRateLimitsData() -> RateLimitsData {
        RateLimitsData(
            currentSession: currentSession.toQuotaInfo(),
            allModels: allModels.toQuotaInfo(),
            sonnetOnly: allModels.toQuotaInfo(), // fallback
            updatedAt: nil
        )
    }
}
```

- [ ] **Step 4: Run tests**

```bash
xcodegen generate && xcodebuild test -project UsageClaude.xcodeproj -scheme UsageClaudeTests 2>&1 | grep -E "Test|PASS|FAIL"
```

Expected: All tests PASS.

- [ ] **Step 5: Commit**

```bash
git add UsageClaude/Services/RateLimitFileService.swift Tests/UsageClaudeTests/RateLimitFileServiceTests.swift
git commit -m "feat: add RateLimitFileService with file watching and legacy format support"
```

---

### Task 6: UsageViewModel + Menu Bar Icon

**Goal:** Create the main view model and the outline circle menu bar icon.

**Files:**
- Create: `UsageClaude/ViewModels/UsageViewModel.swift`
- Create: `UsageClaude/Views/MenuBarIcon.swift`
- Modify: `UsageClaude/UsageClaudeApp.swift`

- [ ] **Step 1: Create UsageViewModel.swift**

```swift
import SwiftUI
import Combine

@Observable
final class UsageViewModel {
    var rateLimits: RateLimitsData?
    var isConnected: Bool = false
    var lastUpdated: Date?
    var showCostPanel: Bool = false
    var selectedQuota: QuotaType

    private var rateLimitService: RateLimitFileService?
    private var pollingTimer: Timer?
    private let refreshInterval: TimeInterval

    init() {
        let stored = UserDefaults.standard.string(forKey: SettingsKeys.selectedQuota)
        self.selectedQuota = QuotaType(rawValue: stored ?? "") ?? .currentSession
        self.refreshInterval = UserDefaults.standard.double(forKey: SettingsKeys.refreshInterval).nonZero
            ?? AppConstants.defaultRefreshInterval
    }

    func start() {
        let service = RateLimitFileService()
        service.onUpdate = { [weak self] data in
            self?.rateLimits = data
            self?.isConnected = true
            self?.lastUpdated = Date()
        }
        service.start()
        self.rateLimitService = service

        // Fallback polling
        pollingTimer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
            if let data = self?.rateLimitService?.readFile() {
                self?.rateLimits = data
                self?.lastUpdated = Date()
            }
        }
    }

    func stop() {
        rateLimitService?.stop()
        pollingTimer?.invalidate()
    }

    var menuBarPercentage: Int {
        rateLimits?.quota(for: selectedQuota).usedPercentage ?? 0
    }

    var isDanger: Bool {
        menuBarPercentage >= AppConstants.warningThreshold
    }

    func setSelectedQuota(_ type: QuotaType) {
        selectedQuota = type
        UserDefaults.standard.set(type.rawValue, forKey: SettingsKeys.selectedQuota)
    }
}

private extension Double {
    var nonZero: Double? {
        self > 0 ? self : nil
    }
}
```

- [ ] **Step 2: Create MenuBarIcon.swift**

```swift
import SwiftUI

struct MenuBarIcon: View {
    let percentage: Int
    let isDanger: Bool

    private let size: CGFloat = 18

    var body: some View {
        ZStack {
            Circle()
                .stroke(isDanger ? Color.red : Color.gray, lineWidth: 1.5)
                .frame(width: size, height: size)

            Text("\(percentage)")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(isDanger ? .red : .primary)
        }
    }
}
```

- [ ] **Step 3: Update UsageClaudeApp.swift**

Replace the file content:

```swift
import SwiftUI

@main
struct UsageClaudeApp: App {
    @State private var viewModel = UsageViewModel()

    var body: some Scene {
        MenuBarExtra {
            VStack {
                Text("UsageClaude")
                    .font(.headline)
                    .padding()
                Text("Session: \(viewModel.rateLimits?.currentSession.usedPercentage ?? 0)%")
                Text("All Models: \(viewModel.rateLimits?.allModels.usedPercentage ?? 0)%")
                Text("Sonnet: \(viewModel.rateLimits?.sonnetOnly.usedPercentage ?? 0)%")
            }
            .padding()
            .frame(width: 300)
        } label: {
            MenuBarIcon(
                percentage: viewModel.menuBarPercentage,
                isDanger: viewModel.isDanger
            )
        }
        .menuBarExtraStyle(.window)
        .onAppear {
            viewModel.start()
        }
    }
}
```

- [ ] **Step 4: Build and run**

```bash
xcodegen generate && xcodebuild -project UsageClaude.xcodeproj -scheme UsageClaude -configuration Debug build 2>&1 | tail -3
```

Expected: `BUILD SUCCEEDED`. Run the app to see the circle icon in menu bar with a number.

- [ ] **Step 5: Commit**

```bash
git add UsageClaude/ViewModels/UsageViewModel.swift UsageClaude/Views/MenuBarIcon.swift UsageClaude/UsageClaudeApp.swift
git commit -m "feat: add UsageViewModel with file watching and menu bar circle icon"
```

---

### Task 7: QuotaRowView + PopoverView

**Goal:** Build the quota row component and main popover layout with header, 3 quotas, and footer.

**Files:**
- Create: `UsageClaude/Views/QuotaRowView.swift`
- Create: `UsageClaude/Views/PopoverView.swift`
- Modify: `UsageClaude/UsageClaudeApp.swift`

- [ ] **Step 1: Create QuotaRowView.swift**

```swift
import SwiftUI

struct QuotaRowView: View {
    let type: QuotaType
    let info: QuotaInfo
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                HStack(spacing: 6) {
                    Text(type.displayName)
                        .font(.system(size: 13, weight: .semibold))
                    Text(type.label)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.quaternary)
                        .clipShape(Capsule())
                    if isSelected {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 5))
                            .foregroundStyle(AppConstants.Colors.claudeBlue)
                    }
                }
                Spacer()
                Text("\(info.usedPercentage)%")
                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                    .foregroundStyle(AppConstants.Colors.forPercentage(info.usedPercentage))
            }

            ProgressView(value: Double(info.usedPercentage), total: 100)
                .tint(AppConstants.Colors.claudeBlue)

            Text(info.resetsAt)
                .font(.system(size: 11))
                .foregroundStyle(AppConstants.Colors.amber)
        }
        .padding(.vertical, 4)
    }
}
```

- [ ] **Step 2: Create PopoverView.swift**

```swift
import SwiftUI

struct PopoverView: View {
    @Bindable var viewModel: UsageViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            headerSection
            Divider().padding(.vertical, 8)

            // Quotas
            if let limits = viewModel.rateLimits {
                quotaSection(limits: limits)
            } else {
                noDataView
            }

            Divider().padding(.vertical, 8)

            // Footer
            footerSection
        }
        .padding(16)
        .frame(width: 420)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Claude Max Plan")
                    .font(.system(size: 14, weight: .bold))
                if let date = viewModel.lastUpdated {
                    Text("Updated \(date, style: .relative) ago")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Circle()
                .fill(viewModel.isConnected ? .green : .red)
                .frame(width: 8, height: 8)
        }
    }

    // MARK: - Quotas

    private func quotaSection(limits: RateLimitsData) -> some View {
        VStack(spacing: 12) {
            ForEach(QuotaType.allCases, id: \.self) { type in
                QuotaRowView(
                    type: type,
                    info: limits.quota(for: type),
                    isSelected: viewModel.selectedQuota == type
                )
            }
        }
    }

    private var noDataView: some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("No data available")
                .font(.system(size: 13, weight: .medium))
            Text("Start Claude Code to see usage")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }

    // MARK: - Footer

    private var footerSection: some View {
        HStack(spacing: 12) {
            Button(action: { /* TODO: settings */ }) {
                Label("Settings", systemImage: "gear")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)

            Button(action: { viewModel.showCostPanel.toggle() }) {
                Label("Calculate", systemImage: "dollarsign.circle")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)

            Spacer()

            Button(action: {
                NSWorkspace.shared.open(URL(string: "https://claude.ai")!)
            }) {
                Label("Claude.ai", systemImage: "arrow.up.right")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)

            Text("v1.0.0")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
    }
}
```

- [ ] **Step 3: Update UsageClaudeApp.swift**

Replace the `MenuBarExtra` content:

```swift
import SwiftUI

@main
struct UsageClaudeApp: App {
    @State private var viewModel = UsageViewModel()

    var body: some Scene {
        MenuBarExtra {
            PopoverView(viewModel: viewModel)
        } label: {
            MenuBarIcon(
                percentage: viewModel.menuBarPercentage,
                isDanger: viewModel.isDanger
            )
        }
        .menuBarExtraStyle(.window)
        .onAppear {
            viewModel.start()
        }
    }
}
```

- [ ] **Step 4: Build and run**

```bash
xcodegen generate && xcodebuild -project UsageClaude.xcodeproj -scheme UsageClaude -configuration Debug build 2>&1 | tail -3
```

Expected: `BUILD SUCCEEDED`. Click the menu bar icon to see the popover with 3 quota rows.

- [ ] **Step 5: Commit**

```bash
git add UsageClaude/Views/QuotaRowView.swift UsageClaude/Views/PopoverView.swift UsageClaude/UsageClaudeApp.swift
git commit -m "feat: add popover view with 3 quota rows, header, and footer"
```

---

### Task 8: Usage History + Chart

**Goal:** Record daily usage snapshots and display a 7-day bar chart.

**Files:**
- Create: `UsageClaude/Services/UsageHistoryService.swift`
- Create: `UsageClaude/Views/UsageChartView.swift`
- Create: `Tests/UsageClaudeTests/UsageHistoryServiceTests.swift`
- Modify: `UsageClaude/Views/PopoverView.swift`
- Modify: `UsageClaude/ViewModels/UsageViewModel.swift`

- [ ] **Step 1: Write tests**

Create `Tests/UsageClaudeTests/UsageHistoryServiceTests.swift`:

```swift
import XCTest
@testable import UsageClaude

final class UsageHistoryServiceTests: XCTestCase {
    var service: UsageHistoryService!
    var tempDir: URL!

    override func setUp() {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        service = UsageHistoryService(directoryPath: tempDir.path)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testRecordAndLoad() {
        let snapshot = DailyUsageSnapshot(
            date: "2026-03-24",
            currentSession: 42,
            allModels: 25,
            sonnetOnly: 14
        )
        service.record(snapshot)
        let history = service.loadHistory()
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history.first?.allModels, 25)
    }

    func testDuplicateDateOverwrites() {
        let snap1 = DailyUsageSnapshot(date: "2026-03-24", currentSession: 10, allModels: 20, sonnetOnly: 5)
        let snap2 = DailyUsageSnapshot(date: "2026-03-24", currentSession: 50, allModels: 60, sonnetOnly: 30)
        service.record(snap1)
        service.record(snap2)
        let history = service.loadHistory()
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history.first?.allModels, 60)
    }

    func testTrimOldEntries() {
        for i in 0..<40 {
            let date = "2026-02-\(String(format: "%02d", (i % 28) + 1))"
            service.record(DailyUsageSnapshot(date: date, currentSession: i, allModels: i, sonnetOnly: i))
        }
        let history = service.loadHistory()
        XCTAssertLessThanOrEqual(history.count, 30)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
xcodegen generate && xcodebuild test -project UsageClaude.xcodeproj -scheme UsageClaudeTests 2>&1 | grep "error"
```

- [ ] **Step 3: Create UsageHistoryService.swift**

```swift
import Foundation

final class UsageHistoryService {
    private let directoryPath: String
    private var filePath: String { "\(directoryPath)/usage_history.json" }

    init(directoryPath: String = AppConstants.historyDirectoryPath) {
        self.directoryPath = directoryPath
    }

    func record(_ snapshot: DailyUsageSnapshot) {
        var history = loadHistory()

        // Replace existing entry for same date, or append
        if let idx = history.firstIndex(where: { $0.date == snapshot.date }) {
            history[idx] = snapshot
        } else {
            history.append(snapshot)
        }

        // Trim to max days
        if history.count > AppConstants.maxHistoryDays {
            history = Array(history.suffix(AppConstants.maxHistoryDays))
        }

        save(history)
    }

    func loadHistory() -> [DailyUsageSnapshot] {
        guard let data = FileManager.default.contents(atPath: filePath) else {
            return []
        }
        return (try? JSONDecoder().decode([DailyUsageSnapshot].self, from: data)) ?? []
    }

    func last7Days() -> [DailyUsageSnapshot] {
        Array(loadHistory().suffix(7))
    }

    private func save(_ history: [DailyUsageSnapshot]) {
        try? FileManager.default.createDirectory(
            atPath: directoryPath,
            withIntermediateDirectories: true
        )
        if let data = try? JSONEncoder().encode(history) {
            FileManager.default.createFile(atPath: filePath, contents: data)
        }
    }
}
```

- [ ] **Step 4: Run tests**

```bash
xcodegen generate && xcodebuild test -project UsageClaude.xcodeproj -scheme UsageClaudeTests 2>&1 | grep -E "Test|PASS|FAIL"
```

Expected: All history tests PASS.

- [ ] **Step 5: Create UsageChartView.swift**

```swift
import SwiftUI
import Charts

struct UsageChartView: View {
    let history: [DailyUsageSnapshot]
    let selectedQuota: QuotaType

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Last 7 Days — \(selectedQuota.displayName)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            if history.isEmpty {
                Text("No history yet")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 100)
            } else {
                Chart(history, id: \.date) { snapshot in
                    BarMark(
                        x: .value("Date", shortDate(snapshot.date)),
                        y: .value("Usage", value(for: snapshot))
                    )
                    .foregroundStyle(AppConstants.Colors.forPercentage(value(for: snapshot)))
                    .cornerRadius(3)
                }
                .chartYScale(domain: 0...100)
                .chartYAxis {
                    AxisMarks(values: [0, 25, 50, 75, 100]) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            Text("\(value.as(Int.self) ?? 0)%")
                                .font(.system(size: 9))
                        }
                    }
                }
                .frame(height: 120)
            }
        }
    }

    private func value(for snapshot: DailyUsageSnapshot) -> Int {
        switch selectedQuota {
        case .currentSession: return snapshot.currentSession
        case .allModels: return snapshot.allModels
        case .sonnetOnly: return snapshot.sonnetOnly
        }
    }

    private func shortDate(_ dateStr: String) -> String {
        // "2026-03-24" -> "24 Mar"
        let parts = dateStr.split(separator: "-")
        guard parts.count == 3 else { return dateStr }
        let months = ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun",
                      "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let month = Int(parts[1]) ?? 0
        let day = parts[2]
        return "\(day) \(months[min(month, 12)])"
    }
}
```

- [ ] **Step 6: Add history recording to UsageViewModel and chart to PopoverView**

In `UsageViewModel.swift`, add:

```swift
// Add property
private var historyService = UsageHistoryService()
var usageHistory: [DailyUsageSnapshot] = []

// In start(), after rateLimitService.onUpdate, add history recording:
// Inside onUpdate closure, add:
    let dateStr = Self.todayString()
    let snapshot = DailyUsageSnapshot(
        date: dateStr,
        currentSession: data.currentSession.usedPercentage,
        allModels: data.allModels.usedPercentage,
        sonnetOnly: data.sonnetOnly.usedPercentage
    )
    self?.historyService.record(snapshot)
    self?.usageHistory = self?.historyService.last7Days() ?? []

// Add helper
static func todayString() -> String {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd"
    return f.string(from: Date())
}

// Also load history in start():
    usageHistory = historyService.last7Days()
```

In `PopoverView.swift`, add between quota section and footer divider:

```swift
// After quotaSection
Divider().padding(.vertical, 8)
UsageChartView(
    history: viewModel.usageHistory,
    selectedQuota: viewModel.selectedQuota
)
```

- [ ] **Step 7: Build and run**

```bash
xcodegen generate && xcodebuild -project UsageClaude.xcodeproj -scheme UsageClaude -configuration Debug build 2>&1 | tail -3
```

Expected: `BUILD SUCCEEDED`. Popover now shows a bar chart section.

- [ ] **Step 8: Commit**

```bash
git add UsageClaude/Services/UsageHistoryService.swift UsageClaude/Views/UsageChartView.swift Tests/UsageClaudeTests/UsageHistoryServiceTests.swift UsageClaude/ViewModels/UsageViewModel.swift UsageClaude/Views/PopoverView.swift
git commit -m "feat: add usage history recording and 7-day bar chart"
```

---

### Task 9: Notification Service

**Goal:** Send macOS notifications when usage exceeds thresholds.

**Files:**
- Create: `UsageClaude/Services/NotificationService.swift`
- Modify: `UsageClaude/ViewModels/UsageViewModel.swift`

- [ ] **Step 1: Create NotificationService.swift**

```swift
import Foundation
import UserNotifications

final class NotificationService {
    private var lastNotifiedWarning: Set<QuotaType> = []
    private var lastNotifiedCritical: Set<QuotaType> = []

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func checkThresholds(for data: RateLimitsData) {
        guard UserDefaults.standard.bool(forKey: SettingsKeys.alertsEnabled) else { return }

        let warningThreshold = UserDefaults.standard.integer(forKey: SettingsKeys.warningThreshold).nonZero
            ?? AppConstants.warningThreshold
        let criticalThreshold = UserDefaults.standard.integer(forKey: SettingsKeys.criticalThreshold).nonZero
            ?? AppConstants.criticalThreshold

        for type in QuotaType.allCases {
            let pct = data.quota(for: type).usedPercentage

            if pct >= criticalThreshold && !lastNotifiedCritical.contains(type) {
                sendNotification(
                    title: "Usage Critical: \(type.displayName)",
                    body: "\(pct)% used. Consider slowing down.",
                    identifier: "critical-\(type.rawValue)"
                )
                lastNotifiedCritical.insert(type)
            } else if pct >= warningThreshold && !lastNotifiedWarning.contains(type) {
                sendNotification(
                    title: "Usage Warning: \(type.displayName)",
                    body: "\(pct)% used. Approaching limit.",
                    identifier: "warning-\(type.rawValue)"
                )
                lastNotifiedWarning.insert(type)
            }

            // Reset if usage drops below threshold (after a reset)
            if pct < warningThreshold {
                lastNotifiedWarning.remove(type)
                lastNotifiedCritical.remove(type)
            }
        }
    }

    private func sendNotification(title: String, body: String, identifier: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: nil // deliver immediately
        )
        UNUserNotificationCenter.current().add(request)
    }
}

private extension Int {
    var nonZero: Int? {
        self > 0 ? self : nil
    }
}
```

- [ ] **Step 2: Wire into UsageViewModel**

In `UsageViewModel.swift`, add:

```swift
// Add property
private var notificationService = NotificationService()

// In start(), add permission request:
    notificationService.requestPermission()

// In onUpdate closure, add:
    self?.notificationService.checkThresholds(for: data)
```

- [ ] **Step 3: Build and run**

```bash
xcodegen generate && xcodebuild -project UsageClaude.xcodeproj -scheme UsageClaude -configuration Debug build 2>&1 | tail -3
```

Expected: `BUILD SUCCEEDED`.

- [ ] **Step 4: Commit**

```bash
git add UsageClaude/Services/NotificationService.swift UsageClaude/ViewModels/UsageViewModel.swift
git commit -m "feat: add threshold notification service (80% warning, 95% critical)"
```

---

### Task 10: Token Usage Service + Cost Panel

**Goal:** Parse JSONL files for token counts and build the cost calculation panel.

**Files:**
- Create: `UsageClaude/Services/TokenUsageService.swift`
- Create: `UsageClaude/Views/CostPanelView.swift`
- Create: `Tests/UsageClaudeTests/TokenUsageServiceTests.swift`
- Modify: `UsageClaude/Views/PopoverView.swift`
- Modify: `UsageClaude/ViewModels/UsageViewModel.swift`

- [ ] **Step 1: Write tests**

Create `Tests/UsageClaudeTests/TokenUsageServiceTests.swift`:

```swift
import XCTest
@testable import UsageClaude

final class TokenUsageServiceTests: XCTestCase {
    var tempDir: URL!

    override func setUp() {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testParseJSONLLine() throws {
        let line = """
        {"type":"assistant","message":{"model":"claude-opus-4-6","usage":{"input_tokens":100,"output_tokens":50,"cache_creation_input_tokens":200,"cache_read_input_tokens":300}},"timestamp":"2026-03-24T10:00:00Z"}
        """
        let entry = TokenUsageService.parseLine(line)
        XCTAssertNotNil(entry)
        XCTAssertEqual(entry?.model, "claude-opus-4-6")
        XCTAssertEqual(entry?.inputTokens, 100)
        XCTAssertEqual(entry?.outputTokens, 50)
        XCTAssertEqual(entry?.cacheCreationTokens, 200)
        XCTAssertEqual(entry?.cacheReadTokens, 300)
    }

    func testParseNonAssistantLine() {
        let line = """
        {"type":"user","message":{"content":"hello"},"timestamp":"2026-03-24T10:00:00Z"}
        """
        let entry = TokenUsageService.parseLine(line)
        XCTAssertNil(entry)
    }

    func testAggregateTokens() {
        let entries: [TokenEntry] = [
            TokenEntry(model: "claude-opus-4-6", inputTokens: 1000, outputTokens: 500, cacheCreationTokens: 0, cacheReadTokens: 0, timestamp: Date()),
            TokenEntry(model: "claude-sonnet-4-6", inputTokens: 2000, outputTokens: 1000, cacheCreationTokens: 0, cacheReadTokens: 0, timestamp: Date()),
        ]
        let summary = TokenUsageService.aggregate(entries)
        XCTAssertEqual(summary.opusInputTokens, 1000)
        XCTAssertEqual(summary.opusOutputTokens, 500)
        XCTAssertEqual(summary.sonnetInputTokens, 2000)
        XCTAssertEqual(summary.sonnetOutputTokens, 1000)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Expected: Compilation error — types not defined.

- [ ] **Step 3: Create TokenUsageService.swift**

```swift
import Foundation

struct TokenEntry {
    let model: String
    let inputTokens: Int
    let outputTokens: Int
    let cacheCreationTokens: Int
    let cacheReadTokens: Int
    let timestamp: Date
}

final class TokenUsageService {
    private let projectsPath: String

    init(projectsPath: String = AppConstants.claudeProjectsPath) {
        self.projectsPath = projectsPath
    }

    func calculateUsageSummary(since: Date? = nil) -> TokenUsageSummary {
        let cutoff = since ?? Calendar.current.date(byAdding: .day, value: -30, to: Date())!
        let entries = scanAllProjects(since: cutoff)
        return Self.aggregate(entries)
    }

    private func scanAllProjects(since cutoff: Date) -> [TokenEntry] {
        var entries: [TokenEntry] = []
        let fm = FileManager.default

        guard let projectDirs = try? fm.contentsOfDirectory(atPath: projectsPath) else {
            return entries
        }

        for dir in projectDirs {
            let projectPath = "\(projectsPath)/\(dir)"
            guard let files = try? fm.contentsOfDirectory(atPath: projectPath) else { continue }

            for file in files where file.hasSuffix(".jsonl") {
                let filePath = "\(projectPath)/\(file)"
                entries.append(contentsOf: parseJSONLFile(at: filePath, since: cutoff))
            }
        }

        return entries
    }

    private func parseJSONLFile(at path: String, since cutoff: Date) -> [TokenEntry] {
        guard let content = try? String(contentsOfFile: path, encoding: .utf8) else {
            return []
        }

        return content.split(separator: "\n").compactMap { line in
            guard let entry = Self.parseLine(String(line)) else { return nil }
            return entry.timestamp >= cutoff ? entry : nil
        }
    }

    static func parseLine(_ line: String) -> TokenEntry? {
        guard let data = line.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["type"] as? String == "assistant",
              let message = json["message"] as? [String: Any],
              let model = message["model"] as? String,
              let usage = message["usage"] as? [String: Any] else {
            return nil
        }

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let timestamp = (json["timestamp"] as? String).flatMap { formatter.date(from: $0) } ?? Date()

        return TokenEntry(
            model: model,
            inputTokens: usage["input_tokens"] as? Int ?? 0,
            outputTokens: usage["output_tokens"] as? Int ?? 0,
            cacheCreationTokens: usage["cache_creation_input_tokens"] as? Int ?? 0,
            cacheReadTokens: usage["cache_read_input_tokens"] as? Int ?? 0,
            timestamp: timestamp
        )
    }

    static func aggregate(_ entries: [TokenEntry]) -> TokenUsageSummary {
        var summary = TokenUsageSummary()

        for entry in entries {
            let isOpus = entry.model.contains("opus")

            if isOpus {
                summary.opusInputTokens += entry.inputTokens
                summary.opusOutputTokens += entry.outputTokens
                summary.opusCacheReadTokens += entry.cacheReadTokens
                summary.opusCacheCreationTokens += entry.cacheCreationTokens
            } else {
                summary.sonnetInputTokens += entry.inputTokens
                summary.sonnetOutputTokens += entry.outputTokens
                summary.sonnetCacheReadTokens += entry.cacheReadTokens
                summary.sonnetCacheCreationTokens += entry.cacheCreationTokens
            }
        }

        return summary
    }
}
```

- [ ] **Step 4: Run tests**

```bash
xcodegen generate && xcodebuild test -project UsageClaude.xcodeproj -scheme UsageClaudeTests 2>&1 | grep -E "Test|PASS|FAIL"
```

Expected: All token tests PASS.

- [ ] **Step 5: Create CostPanelView.swift**

```swift
import SwiftUI

struct CostPanelView: View {
    let rateLimits: RateLimitsData?
    let tokenSummary: TokenUsageSummary?
    let monthlyPrice: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Cost Analysis")
                .font(.system(size: 13, weight: .bold))

            // Subscription Value
            if let limits = rateLimits {
                subscriptionSection(limits: limits)
            }

            Divider()

            // API Equivalent
            if let summary = tokenSummary {
                apiEquivalentSection(summary: summary)
            } else {
                Text("Calculating tokens...")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Text("Approximate calculation")
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(12)
        .background(.quaternary.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func subscriptionSection(limits: RateLimitsData) -> some View {
        let value = CostCalculator.subscriptionValue(
            usedPercentage: limits.allModels.usedPercentage,
            monthlyPrice: monthlyPrice
        )
        return VStack(alignment: .leading, spacing: 4) {
            Text("Subscription Value")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            HStack {
                Text("Used: $\(value.usedValue, specifier: "%.1f")")
                    .font(.system(size: 12))
                Spacer()
                Text("of $\(value.totalValue, specifier: "%.0f")/mo")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            HStack {
                Text("\(value.remainingDays) days left")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("~$\(value.remainingValue, specifier: "%.1f") remaining value")
                    .font(.system(size: 11))
                    .foregroundStyle(AppConstants.Colors.amber)
            }
        }
    }

    private func apiEquivalentSection(summary: TokenUsageSummary) -> some View {
        let apiCost = CostCalculator.apiEquivalentCost(summary: summary)
        let totalTokensM = Double(summary.totalTokens) / 1_000_000

        return VStack(alignment: .leading, spacing: 4) {
            Text("API Equivalent (30 days)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            HStack {
                Text("~\(totalTokensM, specifier: "%.1f")M tokens")
                    .font(.system(size: 12))
                Spacer()
                Text("$\(apiCost, specifier: "%.2f")")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(apiCost > monthlyPrice ? AppConstants.Colors.green : AppConstants.Colors.red)
            }
            if apiCost > monthlyPrice {
                Text("Subscription saves you $\(apiCost - monthlyPrice, specifier: "%.2f")")
                    .font(.system(size: 11))
                    .foregroundStyle(AppConstants.Colors.green)
            } else {
                Text("API would be $\(monthlyPrice - apiCost, specifier: "%.2f") cheaper")
                    .font(.system(size: 11))
                    .foregroundStyle(AppConstants.Colors.red)
            }
        }
    }
}
```

- [ ] **Step 6: Wire into ViewModel and PopoverView**

In `UsageViewModel.swift`, add:

```swift
// Add properties
var tokenSummary: TokenUsageSummary?
private var tokenService = TokenUsageService()

var monthlyPrice: Double {
    let stored = UserDefaults.standard.double(forKey: SettingsKeys.monthlyPrice)
    return stored > 0 ? stored : AppConstants.defaultMonthlyPrice
}

// Add method
func loadCostData() {
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
        let summary = self?.tokenService.calculateUsageSummary()
        DispatchQueue.main.async {
            self?.tokenSummary = summary
        }
    }
}
```

In `PopoverView.swift`, add cost panel after the chart (inside a conditional on `viewModel.showCostPanel`):

```swift
if viewModel.showCostPanel {
    Divider().padding(.vertical, 8)
    CostPanelView(
        rateLimits: viewModel.rateLimits,
        tokenSummary: viewModel.tokenSummary,
        monthlyPrice: viewModel.monthlyPrice
    )
    .onAppear { viewModel.loadCostData() }
}
```

- [ ] **Step 7: Build and run**

```bash
xcodegen generate && xcodebuild -project UsageClaude.xcodeproj -scheme UsageClaude -configuration Debug build 2>&1 | tail -3
```

Expected: `BUILD SUCCEEDED`.

- [ ] **Step 8: Commit**

```bash
git add UsageClaude/Services/TokenUsageService.swift UsageClaude/Views/CostPanelView.swift Tests/UsageClaudeTests/TokenUsageServiceTests.swift UsageClaude/ViewModels/UsageViewModel.swift UsageClaude/Views/PopoverView.swift
git commit -m "feat: add token usage parsing from JSONL and cost calculation panel"
```

---

### Task 11: Settings View + Launch at Login

**Goal:** Settings panel for quota selection, monthly price, alerts, refresh interval, and launch at login.

**Files:**
- Create: `UsageClaude/Views/SettingsView.swift`
- Modify: `UsageClaude/UsageClaudeApp.swift`
- Modify: `UsageClaude/Views/PopoverView.swift`

- [ ] **Step 1: Create SettingsView.swift**

```swift
import SwiftUI
import ServiceManagement

struct SettingsView: View {
    @Bindable var viewModel: UsageViewModel
    @AppStorage(SettingsKeys.monthlyPrice) private var monthlyPrice: Double = AppConstants.defaultMonthlyPrice
    @AppStorage(SettingsKeys.alertsEnabled) private var alertsEnabled: Bool = true
    @AppStorage(SettingsKeys.warningThreshold) private var warningThreshold: Int = AppConstants.warningThreshold
    @AppStorage(SettingsKeys.criticalThreshold) private var criticalThreshold: Int = AppConstants.criticalThreshold
    @AppStorage(SettingsKeys.refreshInterval) private var refreshInterval: Double = AppConstants.defaultRefreshInterval
    @State private var launchAtLogin: Bool = false

    var body: some View {
        Form {
            Section("Menu Bar Display") {
                Picker("Show quota:", selection: $viewModel.selectedQuota) {
                    ForEach(QuotaType.allCases, id: \.self) { type in
                        Text(type.displayName).tag(type)
                    }
                }
                .onChange(of: viewModel.selectedQuota) { _, newValue in
                    viewModel.setSelectedQuota(newValue)
                }
            }

            Section("Cost Calculation") {
                HStack {
                    Text("Monthly subscription: $")
                    TextField("100", value: $monthlyPrice, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 80)
                }
            }

            Section("Alerts") {
                Toggle("Enable notifications", isOn: $alertsEnabled)
                if alertsEnabled {
                    Stepper("Warning at \(warningThreshold)%", value: $warningThreshold, in: 50...95, step: 5)
                    Stepper("Critical at \(criticalThreshold)%", value: $criticalThreshold, in: 60...100, step: 5)
                }
            }

            Section("General") {
                Picker("Refresh interval:", selection: $refreshInterval) {
                    Text("1 minute").tag(60.0)
                    Text("5 minutes").tag(300.0)
                    Text("10 minutes").tag(600.0)
                }

                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        setLaunchAtLogin(newValue)
                    }
            }
        }
        .formStyle(.grouped)
        .frame(width: 350, height: 400)
        .onAppear {
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            print("Launch at login error: \(error)")
        }
    }
}
```

- [ ] **Step 2: Add Settings window to UsageClaudeApp.swift**

Add a second `Scene` inside the `App` body:

```swift
@main
struct UsageClaudeApp: App {
    @State private var viewModel = UsageViewModel()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        MenuBarExtra {
            PopoverView(viewModel: viewModel, openSettings: { openWindow(id: "settings") })
        } label: {
            MenuBarIcon(
                percentage: viewModel.menuBarPercentage,
                isDanger: viewModel.isDanger
            )
        }
        .menuBarExtraStyle(.window)
        .onAppear {
            viewModel.start()
        }

        Window("UsageClaude Settings", id: "settings") {
            SettingsView(viewModel: viewModel)
        }
        .windowResizability(.contentSize)
    }
}
```

- [ ] **Step 3: Update PopoverView footer settings button**

In `PopoverView.swift`, change the Settings button to accept and call the `openSettings` closure:

```swift
// Add to PopoverView
var openSettings: () -> Void = {}

// Update footer settings button:
Button(action: openSettings) {
    Label("Settings", systemImage: "gear")
        .font(.system(size: 11))
}
.buttonStyle(.plain)
```

- [ ] **Step 4: Build and run**

```bash
xcodegen generate && xcodebuild -project UsageClaude.xcodeproj -scheme UsageClaude -configuration Debug build 2>&1 | tail -3
```

Expected: `BUILD SUCCEEDED`. Click Settings in popover to open settings window.

- [ ] **Step 5: Commit**

```bash
git add UsageClaude/Views/SettingsView.swift UsageClaude/UsageClaudeApp.swift UsageClaude/Views/PopoverView.swift
git commit -m "feat: add settings view with launch at login, alerts config, and quota selection"
```

---

### Task 12: Polish + Integration Testing

**Goal:** Final integration: verify all components work together, fix any issues.

**Files:**
- Modify: various files as needed

- [ ] **Step 1: Run full test suite**

```bash
xcodegen generate && xcodebuild test -project UsageClaude.xcodeproj -scheme UsageClaudeTests -configuration Debug 2>&1 | grep -E "Test Suite|Test Case|PASS|FAIL|error"
```

Expected: All tests PASS.

- [ ] **Step 2: Build release version**

```bash
xcodebuild -project UsageClaude.xcodeproj -scheme UsageClaude -configuration Release build 2>&1 | tail -5
```

Expected: `BUILD SUCCEEDED`

- [ ] **Step 3: Manual testing checklist**

Run the app and verify:
- [ ] Circle icon appears in menu bar with a number
- [ ] Circle turns red when usage > 80%
- [ ] Clicking icon opens popover with 3 quotas
- [ ] Progress bars show correct colors per threshold
- [ ] Chart shows data (if history exists)
- [ ] "Calculate" button toggles cost panel
- [ ] Settings button opens settings window
- [ ] "Claude.ai" link opens browser
- [ ] No data message shows when rate_limits.json missing

- [ ] **Step 4: Commit final state**

```bash
git add -A
git commit -m "feat: complete UsageClaude menu bar app v1.0.0"
```
