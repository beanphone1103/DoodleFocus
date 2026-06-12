import XCTest
import SwiftData
@testable import DoodleFocus

@MainActor
final class ReleaseHardeningTests: XCTestCase {
    private static let projectRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    override func setUp() {
        super.setUp()
        clearFocusTimerDefaults()
    }

    override func tearDown() {
        clearFocusTimerDefaults()
        super.tearDown()
    }

    func testStoreKitConfigurationContainsPremiumProductIDs() throws {
        let url = try XCTUnwrap(
            Bundle.main.url(forResource: "DoodleFocus", withExtension: "storekit"),
            "DoodleFocus.storekit must be copied into the test host bundle"
        )
        let data = try Data(contentsOf: url)
        let json = try JSONSerialization.jsonObject(with: data)
        let productIDs = collectProductIDs(from: json)

        XCTAssertTrue(productIDs.contains(PremiumProduct.monthly), "StoreKit config is missing monthly subscription")
        XCTAssertTrue(productIDs.contains(PremiumProduct.annual), "StoreKit config is missing annual subscription")
    }

    func testStoreKitConfigurationKeepsPremiumSubscriptionsInSingleGroup() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "DoodleFocus", withExtension: "storekit"))
        let data = try Data(contentsOf: url)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let groups = try XCTUnwrap(json["subscriptionGroups"] as? [[String: Any]])
        let premiumGroup = try XCTUnwrap(groups.first { $0["name"] as? String == PremiumProduct.subscriptionGroup })
        let subscriptions = try XCTUnwrap(premiumGroup["subscriptions"] as? [[String: Any]])
        let productIDs = Set(subscriptions.compactMap { $0["productID"] as? String })
        let periods = Dictionary(uniqueKeysWithValues: subscriptions.compactMap { item -> (String, String)? in
            guard let id = item["productID"] as? String,
                  let period = item["recurringSubscriptionPeriod"] as? String,
                  let type = item["type"] as? String
            else { return nil }
            XCTAssertEqual(type, "RecurringSubscription")
            return (id, period)
        })

        XCTAssertEqual(productIDs, Set(PremiumProduct.allSubscriptions))
        XCTAssertEqual(periods[PremiumProduct.monthly], "P1M")
        XCTAssertEqual(periods[PremiumProduct.annual], "P1Y")
    }

    func testShopWeeklyPromotionAppliesDiscountedCoinPrice() throws {
        let offer = try XCTUnwrap(ShopPromotions.currentOffers.first)
        let item = try XCTUnwrap(ShopCatalog.item(for: offer.itemID))

        XCTAssertEqual(offer.kind, .weeklyNew)
        XCTAssertEqual(offer.itemID, ShopPromotions.weeklyNewItemID)
        XCTAssertEqual(offer.badgeText, "本週新品")
        XCTAssertEqual(offer.discountText, "8 折")
        XCTAssertEqual(item.id, "deco_plant")
        XCTAssertEqual(item.unlock.coinPrice, 90)
        XCTAssertEqual(offer.effectiveCoinPrice(for: item), 72)
        XCTAssertEqual(ShopPromotions.effectiveCoinPrice(for: item), 72)
    }

    func testPrivacyManifestDeclaresUserDefaultsRequiredReason() throws {
        let url = try XCTUnwrap(
            Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"),
            "PrivacyInfo.xcprivacy must be present in the app bundle"
        )
        let data = try Data(contentsOf: url)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
        )
        let accessedAPIs = try XCTUnwrap(plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let userDefaultsDeclaration = accessedAPIs.first {
            $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults"
        }
        let reasons = userDefaultsDeclaration?["NSPrivacyAccessedAPITypeReasons"] as? [String]

        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
        XCTAssertTrue(reasons?.contains("CA92.1") == true, "UserDefaults usage must declare reason CA92.1")
        XCTAssertEqual((plist["NSPrivacyCollectedDataTypes"] as? [Any])?.count, 0)
        XCTAssertEqual((plist["NSPrivacyTrackingDomains"] as? [Any])?.count, 0)
    }

    func testSwiftDataCurrentSchemaCanCreateAndSaveInMemoryStore() throws {
        let schema = Schema(versionedSchema: DoodleFocusSchemaV1_1.self)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: DoodleFocusMigrationPlan.self,
            configurations: configuration
        )
        let context = container.mainContext

        let task = TodoTask(title: "Release QA", priority: 2, notes: "Migration smoke test")
        let subTask = SubTask(title: "Verify current schema")
        task.subTasks.append(subTask)

        context.insert(task)
        context.insert(DailyMission(title: "Focus once", targetValue: 1, rewardAmount: 10))
        context.insert(PetStatus())
        context.insert(
            FocusSessionLog(
                startedAt: Date().addingTimeInterval(-25 * 60),
                durationSeconds: 25 * 60,
                plannedSeconds: 25 * 60,
                outcome: .completed,
                activity: .study
            )
        )
        TaskTag.builtInSeeds.forEach { context.insert($0) }

        try context.save()

        let savedTasks = try context.fetch(FetchDescriptor<TodoTask>())
        let savedTags = try context.fetch(FetchDescriptor<TaskTag>())
        let savedSessions = try context.fetch(FetchDescriptor<FocusSessionLog>())

        XCTAssertEqual(savedTasks.count, 1)
        XCTAssertEqual(savedTasks.first?.subTasks.count, 1)
        XCTAssertEqual(savedTags.count, TaskTag.builtInSeeds.count)
        XCTAssertEqual(savedSessions.first?.outcome, .completed)
    }

    func testSwiftDataVersionedSchemaDeclaresCurrentModels() {
        let modelNames = Set(DoodleFocusSchemaV1_1.models.map { String(describing: $0) })

        XCTAssertEqual(DoodleFocusSchemaV1.versionIdentifier, Schema.Version(1, 0, 0))
        XCTAssertEqual(DoodleFocusSchemaV1_1.versionIdentifier, Schema.Version(1, 1, 0))
        XCTAssertEqual(
            modelNames,
            ["TodoTask", "SubTask", "DailyMission", "PetStatus", "TaskTag", "FocusSessionLog"]
        )
        XCTAssertEqual(DoodleFocusMigrationPlan.schemas.count, 2)
        XCTAssertEqual(DoodleFocusMigrationPlan.stages.count, 1)
    }

    func testSwiftDataVersionedSchemaCanReopenPersistentFixtureStore() throws {
        let schema = Schema(versionedSchema: DoodleFocusSchemaV1_1.self)
        let storeURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("DoodleFocusMigrationFixture-\(UUID().uuidString).store")
        defer {
            try? FileManager.default.removeItem(at: storeURL)
            try? FileManager.default.removeItem(at: storeURL.appendingPathExtension("shm"))
            try? FileManager.default.removeItem(at: storeURL.appendingPathExtension("wal"))
        }

        do {
            let configuration = ModelConfiguration(schema: schema, url: storeURL)
            let container = try ModelContainer(
                for: schema,
                migrationPlan: DoodleFocusMigrationPlan.self,
                configurations: configuration
            )
            let context = container.mainContext

            let task = TodoTask(title: "Fixture task", priority: 2, notes: "Preserve me")
            task.tagID = "builtin.study"
            context.insert(task)
            context.insert(PetStatus())
            try context.save()
        }

        do {
            let configuration = ModelConfiguration(schema: schema, url: storeURL)
            let reopened = try ModelContainer(
                for: schema,
                migrationPlan: DoodleFocusMigrationPlan.self,
                configurations: configuration
            )
            let tasks = try reopened.mainContext.fetch(FetchDescriptor<TodoTask>())
            let pets = try reopened.mainContext.fetch(FetchDescriptor<PetStatus>())

            XCTAssertEqual(tasks.count, 1)
            XCTAssertEqual(tasks.first?.title, "Fixture task")
            XCTAssertEqual(tasks.first?.tagID, "builtin.study")
            XCTAssertEqual(pets.count, 1)
        }
    }

    func testPetProfileFieldsRemainMigrationFriendly() {
        let pet = PetStatus()

        XCTAssertEqual(pet.customName, "")
        XCTAssertEqual(pet.totalFocusMinutes, 0)

        pet.finishWork(durationMinutes: 25)

        XCTAssertEqual(pet.totalFocusMinutes, 25)
        XCTAssertEqual(pet.coins, 50)
    }

    func testSwiftDataMigrationPlanCanOpenLegacyUnversionedFixtureStore() throws {
        let legacySchema = Schema(DoodleFocusSchema.currentModels)
        let currentSchema = Schema(versionedSchema: DoodleFocusSchemaV1_1.self)
        let storeURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("DoodleFocusLegacyMigrationFixture-\(UUID().uuidString).store")
        defer {
            try? FileManager.default.removeItem(at: storeURL)
            try? FileManager.default.removeItem(at: storeURL.appendingPathExtension("shm"))
            try? FileManager.default.removeItem(at: storeURL.appendingPathExtension("wal"))
        }

        do {
            let configuration = ModelConfiguration(schema: legacySchema, url: storeURL)
            let container = try ModelContainer(for: legacySchema, configurations: configuration)
            let context = container.mainContext

            let pet = PetStatus()
            pet.mood = 64
            pet.coins = 420
            pet.ownedPetIDs = ["pet_bear", "pet_rabbit"]
            pet.activePetID = "pet_rabbit"
            pet.ownedItemIDs = ["hat_graduation"]
            pet.equippedItemIDs = ["hat_graduation"]
            pet.streakDays = 5

            let task = TodoTask(title: "Legacy migration task", priority: 2, notes: "old store payload")
            task.tagID = "builtin.work"
            let subTask = SubTask(title: "Legacy subtask")
            task.subTasks.append(subTask)

            context.insert(pet)
            context.insert(task)
            context.insert(DailyMission(title: "Legacy mission", targetValue: 2, rewardAmount: 12))
            context.insert(TaskTag(id: "legacy.custom", name: "Legacy", colorHex: "#4477AA", iconSystemName: "tag.fill", petActivityHint: .work))
            try context.save()
        }

        do {
            let configuration = ModelConfiguration(schema: currentSchema, url: storeURL)
            let reopened = try ModelContainer(
                for: currentSchema,
                migrationPlan: DoodleFocusMigrationPlan.self,
                configurations: configuration
            )
            let context = reopened.mainContext
            let tasks = try context.fetch(FetchDescriptor<TodoTask>())
            let pets = try context.fetch(FetchDescriptor<PetStatus>())
            let missions = try context.fetch(FetchDescriptor<DailyMission>())
            let tags = try context.fetch(FetchDescriptor<TaskTag>())
            let sessions = try context.fetch(FetchDescriptor<FocusSessionLog>())

            XCTAssertEqual(tasks.count, 1)
            XCTAssertEqual(tasks.first?.title, "Legacy migration task")
            XCTAssertEqual(tasks.first?.tagID, "builtin.work")
            XCTAssertEqual(tasks.first?.subTasks.first?.title, "Legacy subtask")
            XCTAssertEqual(pets.first?.coins, 420)
            XCTAssertEqual(pets.first?.activePetID, "pet_rabbit")
            XCTAssertEqual(pets.first?.ownedPetIDs, ["pet_bear", "pet_rabbit"])
            XCTAssertEqual(pets.first?.equippedItemIDs, ["hat_graduation"])
            XCTAssertEqual(pets.first?.streakDays, 5)
            XCTAssertEqual(missions.first?.title, "Legacy mission")
            XCTAssertEqual(tags.first?.id, "legacy.custom")
            XCTAssertEqual(sessions.count, 0)
        }
    }

    func testAppIconAndLaunchScreenAssetsAreWired() throws {
        let appIconURL = Self.projectRoot.appendingPathComponent("DoodleFocus/Assets.xcassets/AppIcon.appiconset/Contents.json")
        let launchMarkURL = Self.projectRoot.appendingPathComponent("DoodleFocus/Assets.xcassets/LaunchMark.imageset/Contents.json")
        let launchBackgroundURL = Self.projectRoot.appendingPathComponent("DoodleFocus/Assets.xcassets/LaunchBackground.colorset/Contents.json")
        let infoPlistURL = Self.projectRoot.appendingPathComponent("DoodleFocus/Info.plist")

        let appIconData = try Data(contentsOf: appIconURL)
        let appIconJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: appIconData) as? [String: Any])
        let images = try XCTUnwrap(appIconJSON["images"] as? [[String: Any]])
        let filenames = Set(images.compactMap { $0["filename"] as? String })

        XCTAssertEqual(filenames, ["AppIcon-Light.png", "AppIcon-Dark.png", "AppIcon-Tinted.png"])
        for filename in filenames {
            XCTAssertTrue(FileManager.default.fileExists(atPath: appIconURL.deletingLastPathComponent().appendingPathComponent(filename).path))
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: launchMarkURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: launchBackgroundURL.path))

        let plistData = try Data(contentsOf: infoPlistURL)
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any])
        let launchScreen = try XCTUnwrap(plist["UILaunchScreen"] as? [String: String])
        XCTAssertEqual(launchScreen["UIImageName"], "LaunchMark")
        XCTAssertEqual(launchScreen["UIColorName"], "LaunchBackground")
    }

    func testReleasePlistDoesNotDeclareBackgroundProcessing() throws {
        let infoPlistURL = Self.projectRoot.appendingPathComponent("DoodleFocus/Info.plist")
        let plistData = try Data(contentsOf: infoPlistURL)
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any])
        let modes = try XCTUnwrap(plist["UIBackgroundModes"] as? [String])

        XCTAssertEqual(modes, ["fetch"])
        XCTAssertFalse(modes.contains("processing"))
    }

    func testProjectDeploymentTargetIsReleaseFriendly() throws {
        let pbxprojURL = Self.projectRoot.appendingPathComponent("DoodleFocus.xcodeproj/project.pbxproj")
        let pbxproj = try String(contentsOf: pbxprojURL)

        XCTAssertFalse(pbxproj.contains("IPHONEOS_DEPLOYMENT_TARGET = 26.2;"))
        XCTAssertTrue(pbxproj.contains("IPHONEOS_DEPLOYMENT_TARGET = 17.0;"))
        XCTAssertFalse(pbxproj.contains("INFOPLIST_KEY_UILaunchScreen_Generation = YES;"))
        XCTAssertFalse(pbxproj.contains("ENABLE_ON_DEMAND_RESOURCES = YES;"))
        XCTAssertFalse(pbxproj.contains("SUPPORTS_ON_DEMAND_RESOURCES = YES;"))
        XCTAssertTrue(pbxproj.contains("ENABLE_ON_DEMAND_RESOURCES = NO;"))
        XCTAssertTrue(pbxproj.contains("SUPPORTS_ON_DEMAND_RESOURCES = NO;"))
    }

    func testProjectTargetsIPhoneOnlyUntilIPadLayoutIsReady() throws {
        let pbxprojURL = Self.projectRoot.appendingPathComponent("DoodleFocus.xcodeproj/project.pbxproj")
        let pbxproj = try String(contentsOf: pbxprojURL)

        XCTAssertFalse(pbxproj.contains("TARGETED_DEVICE_FAMILY = \"1,2\";"))
        XCTAssertTrue(pbxproj.contains("TARGETED_DEVICE_FAMILY = 1;"))
    }

    func testLiveActivityExtensionContainsActivityConfiguration() throws {
        let liveActivity = try String(contentsOf: Self.projectRoot.appendingPathComponent("FocusLiveActivityExtension/FocusLiveActivityWidget.swift"))
        let widgetBundle = try String(contentsOf: Self.projectRoot.appendingPathComponent("FocusLiveActivityExtension/FocusLiveActivityExtensionBundle.swift"))
        let infoPlistURL = Self.projectRoot.appendingPathComponent("DoodleFocus/Info.plist")
        let plistData = try Data(contentsOf: infoPlistURL)
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any])

        XCTAssertTrue(liveActivity.contains("ActivityConfiguration(for: FocusActivityAttributes.self)"))
        XCTAssertTrue(liveActivity.contains("DynamicIsland"))
        XCTAssertTrue(widgetBundle.contains("FocusLiveActivityWidget()"))
        XCTAssertEqual(plist["NSSupportsLiveActivities"] as? Bool, true)
    }

    func testSubscriptionAndPrivacySupportEntrypointsExist() throws {
        let shop = try String(contentsOf: Self.projectRoot.appendingPathComponent("DoodleFocus/Features/Shop/ShopView.swift"))

        XCTAssertTrue(shop.contains("https://apps.apple.com/account/subscriptions"))
        XCTAssertTrue(shop.contains("premiumManageSubscriptionsLink"))
        XCTAssertTrue(shop.contains("privacySupportButton"))
        XCTAssertTrue(shop.contains("privacySupportSheet"))
        XCTAssertTrue(shop.contains("購買正在等待核准（Ask to Buy）"))
        XCTAssertTrue(shop.contains("userFacingStoreKitError"))
    }

    func testStoreReviewRequestIsGatedAfterCompletedFocusSessions() throws {
        let focusTimer = try String(contentsOf: Self.projectRoot.appendingPathComponent("DoodleFocus/Features/Focus/FocusTimerView.swift"))

        XCTAssertTrue(focusTimer.contains("@Environment(\\.requestReview)"))
        XCTAssertTrue(focusTimer.contains("ReviewPrompt.completedFocusCount"))
        XCTAssertTrue(focusTimer.contains("ReviewPrompt.didRequestReview"))
        XCTAssertTrue(focusTimer.contains("completedFocusCountForReview >= 3"))
        XCTAssertTrue(focusTimer.contains("requestReview()"))
    }

    func testCriticalAccessibilityIdentifiersExistForUITests() throws {
        let sourceFiles = [
            Self.projectRoot.appendingPathComponent("DoodleFocus/Features/Home/HomeView.swift"),
            Self.projectRoot.appendingPathComponent("DoodleFocus/Features/Home/TaskDrawerView.swift"),
            Self.projectRoot.appendingPathComponent("DoodleFocus/DesignSystem/HandDrawnTabBar.swift"),
            Self.projectRoot.appendingPathComponent("DoodleFocus/Features/Focus/FocusTimerView.swift"),
            Self.projectRoot.appendingPathComponent("DoodleFocus/Features/Focus/FocusTaskPicker.swift"),
            Self.projectRoot.appendingPathComponent("DoodleFocus/Features/Shop/ShopView.swift")
        ]
        let source = try sourceFiles.map { try String(contentsOf: $0) }.joined(separator: "\n")

        [
            "homeFocusShortcutButton",
            "homeAddTaskButton",
            "homeEmptyAddTaskButton",
            "homePetStage",
            "taskDrawerToggleButton",
            "taskDrawerBookButton",
            "homeTaskDrawer",
            "tab.home",
            "tab.shop",
            "focusStartButton",
            "focusTaskBindingButton",
            "focusTaskPicker.task.",
            "shopCategory.",
            "shopItem.",
            "premiumPaywallButton",
            "premiumPaywallRestoreButton",
            "premiumPaywallStatusMessage",
            "premiumManageSubscriptionsLink",
            "privacySupportButton",
            "privacySupportSheet"
        ].forEach { identifier in
            XCTAssertTrue(source.contains(identifier), "Missing accessibility identifier \(identifier)")
        }
    }

    func testAccessibilitySourceContainsVoiceOverDynamicTypeAndReduceMotionHooks() throws {
        let sourceFiles = [
            Self.projectRoot.appendingPathComponent("DoodleFocus/Features/Focus/FocusTimerView.swift"),
            Self.projectRoot.appendingPathComponent("DoodleFocus/Features/Pet/PetAnimationView.swift"),
            Self.projectRoot.appendingPathComponent("DoodleFocus/Features/Shop/ShopView.swift"),
            Self.projectRoot.appendingPathComponent("DoodleFocus/Features/Focus/FocusTaskPicker.swift")
        ]
        let source = try sourceFiles.map { try String(contentsOf: $0) }.joined(separator: "\n")

        [
            "accessibilityReduceMotion",
            "@ScaledMetric",
            "formattedAccessibilityTime",
            "accessibilityHint",
            "accessibilityLabel"
        ].forEach { hook in
            XCTAssertTrue(source.contains(hook), "Missing accessibility hardening hook \(hook)")
        }
    }

    func testFocusTimerLongSessionStartsAndPersistsStableState() {
        let service = FocusTimerService()
        service.onFocusInterrupted = { _, _, _, _, _, _ in }

        service.start(duration: 8 * 60 * 60, activity: .study)

        XCTAssertTrue(service.isRunning)
        XCTAssertFalse(service.isPaused)
        XCTAssertEqual(service.totalTime, 8 * 60 * 60, accuracy: 0.1)
        XCTAssertEqual(service.timeRemaining, 8 * 60 * 60, accuracy: 1.0)
        XCTAssertEqual(service.progress, 1.0, accuracy: 0.001)
        XCTAssertEqual(service.currentActivity, .study)

        service.stop()
    }

    func testFocusTimerColdLaunchRestoresAttachedSessionAndActivity() throws {
        let defaults = UserDefaults.standard
        let taskID = UUID()
        let subID = UUID()
        defaults.set(Date().addingTimeInterval(60 * 60).timeIntervalSince1970, forKey: "FocusTimer.targetDate")
        defaults.set(60 * 60, forKey: "FocusTimer.totalTime")
        defaults.set(false, forKey: "FocusTimer.isPaused")
        defaults.set(taskID.uuidString, forKey: "FocusTimer.attachedTaskID")
        defaults.set(subID.uuidString, forKey: "FocusTimer.attachedSubID")
        defaults.set(PetActivity.study.rawValue, forKey: "FocusTimer.activity")

        let service = FocusTimerService()
        service.onFocusInterrupted = { _, _, _, _, _, _ in }
        defer { service.stop() }

        XCTAssertTrue(service.isRunning)
        XCTAssertFalse(service.isPaused)
        XCTAssertEqual(service.totalTime, 60 * 60, accuracy: 0.1)
        XCTAssertGreaterThan(service.timeRemaining, 59 * 60)
        XCTAssertEqual(service.attachedTodoTaskID, taskID)
        XCTAssertEqual(service.attachedSubTaskID, subID)
        XCTAssertEqual(service.currentActivity, .study)
    }

    func testFocusTimerColdLaunchExpiredSessionWritesPendingReward() throws {
        let defaults = UserDefaults.standard
        let taskID = UUID()
        let subID = UUID()
        defaults.set(Date().addingTimeInterval(-60).timeIntervalSince1970, forKey: "FocusTimer.targetDate")
        defaults.set(25 * 60, forKey: "FocusTimer.totalTime")
        defaults.set(false, forKey: "FocusTimer.isPaused")
        defaults.set(taskID.uuidString, forKey: "FocusTimer.attachedTaskID")
        defaults.set(subID.uuidString, forKey: "FocusTimer.attachedSubID")
        defaults.set(PetActivity.work.rawValue, forKey: "FocusTimer.activity")

        let service = FocusTimerService()

        XCTAssertFalse(service.isRunning)
        XCTAssertFalse(service.isPaused)
        XCTAssertEqual(service.currentActivity, .generic)
        let pending = try XCTUnwrap(FocusTimerService.loadPendingReward())
        XCTAssertEqual(pending.seconds, 25 * 60, accuracy: 0.1)
        XCTAssertEqual(pending.taskID, taskID)
        XCTAssertEqual(pending.subID, subID)
    }

    func testAppStoreMetadataDraftContainsReviewAndPrivacyEssentials() throws {
        let metadata = try String(contentsOf: Self.projectRoot.appendingPathComponent("APP_STORE_METADATA_DRAFT.md"))

        [
            PremiumProduct.monthly,
            PremiumProduct.annual,
            "Restore Purchases",
            "No account required",
            "stored locally on device",
            "Notification permission is requested only after the user starts a focus session"
        ].forEach { phrase in
            XCTAssertTrue(metadata.contains(phrase), "Metadata draft missing: \(phrase)")
        }
    }

    func testNotificationAuthorizationCanBeCheckedWithoutPrompting() async {
        _ = await NotificationService.shared.hasNotificationAuthorization()
    }

    private func clearFocusTimerDefaults() {
        [
            "FocusTimer.targetDate",
            "FocusTimer.totalTime",
            "FocusTimer.isPaused",
            "FocusTimer.remainingTime",
            "FocusTimer.attachedTaskID",
            "FocusTimer.attachedSubID",
            "FocusTimer.activity",
            FocusTimerService.pendingRewardKey
        ].forEach {
            UserDefaults.standard.removeObject(forKey: $0)
        }
    }

    private func collectProductIDs(from value: Any) -> Set<String> {
        if let dictionary = value as? [String: Any] {
            let directID = dictionary["productID"] as? String
            let nestedIDs = dictionary.values.reduce(into: Set<String>()) { result, nestedValue in
                result.formUnion(collectProductIDs(from: nestedValue))
            }
            if let directID {
                return nestedIDs.union([directID])
            }
            return nestedIDs
        }

        if let array = value as? [Any] {
            return array.reduce(into: Set<String>()) { result, nestedValue in
                result.formUnion(collectProductIDs(from: nestedValue))
            }
        }

        return []
    }
}
