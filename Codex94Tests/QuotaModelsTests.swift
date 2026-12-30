import XCTest
@testable import Codex94

final class QuotaModelsTests: XCTestCase {
    private let codex = LocatedCodex(
        executableURL: URL(fileURLWithPath: "/Applications/ChatGPT.app/Contents/Resources/codex"),
        version: "codex-cli 1.0.0",
        source: .chatGPTApp
    )

    func testRemainingPercentIsClamped() {
        XCTAssertEqual(window(.weekly, used: Int.min).remainingPercent, 100)
        XCTAssertEqual(window(.weekly, used: -20).remainingPercent, 100)
        XCTAssertEqual(window(.weekly, used: 0).remainingPercent, 100)
        XCTAssertEqual(window(.weekly, used: 35).remainingPercent, 65)
        XCTAssertEqual(window(.weekly, used: 100).remainingPercent, 0)
        XCTAssertEqual(window(.weekly, used: 130).remainingPercent, 0)
        XCTAssertEqual(window(.weekly, used: Int.max).remainingPercent, 0)
    }

    func testFractionalWindowsPreserveAuthoritativeValuesAndRejectInvalidPercentages() throws {
        let fractional = try XCTUnwrap(QuotaWindowSnapshot(
            kind: .weekly, fractionalUsedPercent: 37.25, windowMinutes: 10_080, resetsAt: nil
        ))
        XCTAssertEqual(fractional.preciseUsedPercent, 37.25)
        XCTAssertEqual(fractional.preciseRemainingPercent, 62.75)
        XCTAssertEqual(fractional.usedPercent, 37, "Legacy integer consumers retain a bounded projection")
        XCTAssertEqual(fractional.remainingPercent, 63)
        let decoded = try JSONDecoder().decode(QuotaWindowSnapshot.self, from: JSONEncoder().encode(fractional))
        XCTAssertEqual(decoded, fractional)
        for invalid in [Double.nan, .infinity, -.infinity, -0.1, 100.1] {
            XCTAssertNil(QuotaWindowSnapshot(kind: .fiveHour, fractionalUsedPercent: invalid, windowMinutes: 300, resetsAt: nil))
        }
        for valid in [0.0, 0.01, 99.99, 100] {
            let value = try XCTUnwrap(QuotaWindowSnapshot(kind: .fiveHour, fractionalUsedPercent: valid, windowMinutes: 300, resetsAt: nil))
            XCTAssertEqual(value.preciseRemainingPercent, 100 - valid, accuracy: 0.000_000_001)
        }
    }

    func testLegacyWindowEncodingAndStrictFractionalDecodingStaySeparate() throws {
        let legacy = window(.weekly, used: Int.max)
        let encoded = try JSONEncoder().encode(legacy)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertNil(json["preciseUsedPercent"])
        XCTAssertEqual(try JSONDecoder().decode(QuotaWindowSnapshot.self, from: encoded), legacy)
        for value in [
            #"{"kind":"weekly","usedPercent":1,"preciseUsedPercent":1.5}"#,
            #"{"kind":"weekly","usedPercent":101,"preciseUsedPercent":101}"#,
            #"{"kind":"weekly","usedPercent":0,"preciseUsedPercent":-0.1}"#,
            #"{"kind":"weekly","usedPercent":1.5}"#
        ] {
            XCTAssertThrowsError(try JSONDecoder().decode(QuotaWindowSnapshot.self, from: Data(value.utf8)))
        }
    }

    func testFractionalSelectionDoesNotLoseOrderingToIntegerRounding() throws {
        let first = try XCTUnwrap(QuotaWindowSnapshot(kind: .fiveHour, fractionalUsedPercent: 89.6, windowMinutes: 300, resetsAt: nil))
        let lower = try XCTUnwrap(QuotaWindowSnapshot(kind: .weekly, fractionalUsedPercent: 89.8, windowMinutes: 10_080, resetsAt: nil))
        XCTAssertEqual(first.remainingPercent, lower.remainingPercent)
        let defaultBucket = QuotaBucketSnapshot(limitID: "default", limitName: nil, planType: nil, windows: [first])
        let additional = QuotaBucketSnapshot(limitID: "model", limitName: "Model", planType: nil, windows: [lower])
        let snapshot = QuotaSnapshot(
            buckets: [defaultBucket, additional], defaultLimitID: "default", fetchedAt: Date(timeIntervalSince1970: 1_900_000_000),
            account: nil, codex: nil, provider: .claude
        )
        XCTAssertEqual(snapshot.automaticResolvedWindow?.bucket.limitID, "model")
        XCTAssertEqual(snapshot.displayName(for: defaultBucket), "Claude")
        XCTAssertEqual(snapshot.removingAccount().provider, .claude)
        XCTAssertNil(defaultBucket.window(.weekly), "An absent window must not become a manufactured zero")
        let combined = QuotaBucketSnapshot(limitID: "same", limitName: nil, planType: nil, windows: [first, lower])
        XCTAssertEqual(combined.mostConstrainedWindow?.kind, .weekly)
        let codexSnapshot = QuotaSnapshot(buckets: [defaultBucket], defaultLimitID: "default", fetchedAt: snapshot.fetchedAt, account: nil, codex: nil)
        XCTAssertEqual(codexSnapshot.provider, .codex)
        XCTAssertEqual(codexSnapshot.displayName(for: defaultBucket), "Codex")
    }

    func testFractionalFormattingAndSeverityDoNotUseRoundedThresholds() {
        XCTAssertEqual(QuotaFormatting.percent(precise: 74.75), "74.8%")
        XCTAssertEqual(QuotaFormatting.percent(precise: 74.75, language: .simplifiedChinese), "74.8%")
        XCTAssertEqual(QuotaFormatting.percent(precise: 50), "50%")
        XCTAssertEqual(QuotaFormatting.percent(precise: nil), "--")
        XCTAssertEqual(QuotaFormatting.percent(precise: .nan), "--")
        XCTAssertEqual(QuotaLevel(preciseRemainingPercent: 49.9), .warning)
        XCTAssertEqual(QuotaLevel(preciseRemainingPercent: 19.9), .critical)
        XCTAssertEqual(QuotaLevel(preciseRemainingPercent: nil), .unknown)
        let presentation = StatusPresentation(
            remainingPercent: 50, connectionState: .connected, isRefreshing: false,
            lastSuccessfulFetch: nil, preciseRemainingPercent: 49.9
        )
        XCTAssertEqual(presentation.quotaLevel, .warning)
    }

    func testFractionalAccessibilitySummaryKeepsProviderAndDetailedPercentage() throws {
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        let window = try XCTUnwrap(QuotaWindowSnapshot(
            kind: .weekly, fractionalUsedPercent: 37.5, windowMinutes: 10_080, resetsAt: nil
        ))
        let presentation = StatusPresentation(
            remainingPercent: window.remainingPercent, connectionState: .connected,
            isRefreshing: false, lastSuccessfulFetch: now,
            preciseRemainingPercent: window.preciseRemainingPercent
        )
        for language in [LanguagePreference.english, .simplifiedChinese] {
            let text = StatusAccessibilityString.quotaSummary(
                bucketName: "Claude", window: window, presentation: presentation,
                now: now, language: language
            )
            XCTAssertTrue(text.hasPrefix("Claude"))
            XCTAssertTrue(text.contains("62.5%"), "Detailed accessibility must not use the rounded compatibility field")
            XCTAssertFalse(text.contains("Codex"))
        }
    }

    func testParserPreservesExtremePercentagesWhileProjectionClampsSafely() throws {
        for used in [Int.min, -1, 0, 100, 101, Int.max] {
            let parsed = try parse([
                "rateLimits": [
                    "secondary": ["usedPercent": used, "windowDurationMins": 10_080]
                ]
            ])
            let weekly = try XCTUnwrap(parsed.defaultBucket?.window(.weekly))
            XCTAssertEqual(weekly.usedPercent, used)
            XCTAssertEqual(weekly.remainingPercent, used <= 0 ? 100 : 0)
        }
    }

    func testResetCreditsUsesAuthoritativeTopLevelCountAndIgnoresDetails() throws {
        for count in [0, 1, 3, Int.max] {
            let parsed = try parse([
                "rateLimits": [
                    "secondary": ["usedPercent": 20, "windowDurationMins": 10_080],
                    "rateLimitResetCredits": ["availableCount": 99]
                ],
                "rateLimitResetCredits": [
                    "availableCount": count,
                    "credits": [["id": "private-credit-id", "expiresAt": 2_000_000_000]],
                    "hasMore": true
                ]
            ])

            XCTAssertEqual(parsed.resetCreditsAvailableCount, count)
            XCTAssertEqual(parsed.defaultBucket?.window(.weekly)?.usedPercent, 20)
        }
    }

    func testMissingNullOrInvalidResetCreditCountsRemainUnknown() throws {
        let invalidCredits: [Any] = [
            NSNull(),
            "unavailable",
            ["credits": [["id": "not-a-count"]]],
            ["availableCount": NSNull()],
            ["availableCount": true],
            ["availableCount": false],
            ["availableCount": -1],
            ["availableCount": 1.5],
            ["availableCount": 1.0],
            ["availableCount": "3"],
            ["availableCount": NSNumber(value: UInt64.max)]
        ]
        let limits: [String: Any] = [
            "rateLimits": [
                "secondary": ["usedPercent": 20, "windowDurationMins": 10_080],
                "rateLimitResetCredits": ["availableCount": 99]
            ]
        ]
        XCTAssertNil(try parse(limits).resetCreditsAvailableCount)
        for invalid in invalidCredits {
            var result = limits
            result["rateLimitResetCredits"] = invalid
            let parsed = try parse(result)
            XCTAssertNil(parsed.resetCreditsAvailableCount, "Rejected value: \(invalid)")
            XCTAssertNotNil(parsed.defaultBucket?.window(.weekly))
        }
    }

    func testRemovingAccountPreservesResetCreditsWithoutRequiringIdentity() {
        let original = QuotaSnapshot(
            buckets: [bucket("codex", windows: [window(.weekly, used: 20)])],
            defaultLimitID: "codex",
            fetchedAt: Date(timeIntervalSince1970: 1_900_000_000),
            account: AccountSummary(type: "chatgpt", email: "private@example.com", planType: "pro"),
            codex: codex,
            resetCreditsAvailableCount: 3
        )

        let quotaOnly = original.removingAccount()
        XCTAssertNil(quotaOnly.account)
        XCTAssertEqual(quotaOnly.resetCreditsAvailableCount, 3)
        XCTAssertEqual(quotaOnly.buckets, original.buckets)
        XCTAssertEqual(quotaOnly.codex, original.codex)
        XCTAssertNil(snapshot(defaultLimitID: "codex", buckets: []).resetCreditsAvailableCount)
    }

    func testFirstAvailableBucketSkipsEmptyDefaultAndHiddenBuckets() {
        let snapshot = snapshot(
            defaultLimitID: "default",
            buckets: [
                bucket("default", windows: []),
                bucket("hidden", windows: [window(.weekly, used: 99)]),
                bucket("b", name: "Beta", windows: [window(.weekly, used: 40)]),
                bucket("a", name: "Alpha", windows: [window(.weekly, used: 20)])
            ]
        )
        XCTAssertEqual(snapshot.firstAvailableBucket?.limitID, "a")
        XCTAssertNil(self.snapshot(
            defaultLimitID: "default", buckets: [bucket("default", windows: [])]
        ).firstAvailableBucket)
    }

    func testMenuBarPercentFormattingStates() {
        XCTAssertEqual(QuotaFormatting.percent(nil), "--")
        XCTAssertEqual(QuotaFormatting.percent(9), "9%")
        XCTAssertEqual(QuotaFormatting.percent(71), "71%")
        XCTAssertEqual(QuotaFormatting.percent(100), "100%")
        // Defensive display inputs, not values produced by the clamped quota model.
        XCTAssertEqual(QuotaFormatting.percent(-1), "0%")
        XCTAssertEqual(QuotaFormatting.percent(101), "100%+")
    }

    func testAutomaticSelectionChoosesLowestRemainingAcrossBuckets() {
        let snapshot = snapshot(
            defaultLimitID: "default-v2",
            buckets: [
                bucket(
                    "default-v2",
                    windows: [window(.fiveHour, used: 20), window(.weekly, used: 75)]
                ),
                bucket(
                    "model-special",
                    name: "Spark",
                    windows: [window(.fiveHour, used: 90), window(.weekly, used: 10)]
                )
            ]
        )

        XCTAssertEqual(snapshot.automaticResolvedWindow?.bucket.limitID, "model-special")
        XCTAssertEqual(snapshot.automaticResolvedWindow?.window.kind, .fiveHour)
        XCTAssertEqual(snapshot.automaticResolvedWindow?.window.remainingPercent, 10)
    }

    func testAutomaticTieBreakPrefersDefaultThenWindowKind() {
        let snapshot = snapshot(
            defaultLimitID: "default-v2",
            buckets: [
                bucket(
                    "default-v2",
                    windows: [window(.weekly, used: 50), window(.fiveHour, used: 50)]
                ),
                bucket("alpha", name: "Alpha", windows: [window(.fiveHour, used: 50)])
            ]
        )

        XCTAssertEqual(snapshot.automaticResolvedWindow?.bucket.limitID, "default-v2")
        XCTAssertEqual(snapshot.automaticResolvedWindow?.window.kind, .fiveHour)
    }

    func testAutomaticTieBreakSortsNamedBucketsByNameThenID() throws {
        let snapshot = snapshot(
            defaultLimitID: "default-v2",
            buckets: [
                bucket("default-v2", windows: [window(.weekly, used: 10)]),
                bucket("z-model", name: "Alpha", windows: [window(.weekly, used: 80)]),
                bucket("a-model", name: "Alpha", windows: [window(.weekly, used: 80)]),
                bucket("beta", name: "Beta", windows: [window(.weekly, used: 80)])
            ]
        )

        XCTAssertEqual(snapshot.automaticResolvedWindow?.bucket.limitID, "a-model")
        XCTAssertEqual(
            snapshot.displayName(for: try XCTUnwrap(snapshot.bucket(id: "a-model"))),
            "Alpha (1)"
        )
        XCTAssertEqual(
            snapshot.displayName(for: try XCTUnwrap(snapshot.bucket(id: "z-model"))),
            "Alpha (2)"
        )

        let longName = "GPT-5.3-Codex-Spark-Experimental-Preview"
        let longSnapshot = self.snapshot(
            defaultLimitID: "default-v2",
            buckets: [
                bucket("default-v2", windows: [window(.weekly, used: 10)]),
                bucket("a-long", name: longName, windows: [window(.weekly, used: 80)]),
                bucket("z-long", name: longName, windows: [window(.weekly, used: 80)])
            ]
        )
        let first = QuotaFormatting.shortBucketName(
            longSnapshot.displayName(for: try XCTUnwrap(longSnapshot.bucket(id: "a-long")))
        )
        let second = QuotaFormatting.shortBucketName(
            longSnapshot.displayName(for: try XCTUnwrap(longSnapshot.bucket(id: "z-long")))
        )
        XCTAssertNotEqual(first, second)
        XCTAssertTrue(first.hasSuffix(" (1)"))
        XCTAssertTrue(second.hasSuffix(" (2)"))
    }

    func testExplicitDefaultSelectionTracksOpaqueDefaultLimitID() {
        let snapshot = snapshot(
            defaultLimitID: "opaque-default",
            buckets: [bucket("opaque-default", windows: [window(.weekly, used: 14)])]
        )

        XCTAssertEqual(
            snapshot.resolved(.defaultBucket(.weekly))?.bucket.limitID,
            "opaque-default"
        )
        XCTAssertNil(snapshot.resolved(.defaultBucket(.fiveHour)))
    }

    func testParserHidesNullFiveHourAndKeepsWeekly() throws {
        let result: [String: Any] = [
            "rateLimits": [
                "planType": "pro",
                "primary": NSNull(),
                "secondary": [
                    "usedPercent": 21,
                    "windowDurationMins": 10_080,
                    "resetsAt": 2_000_000_000
                ]
            ]
        ]

        let snapshot = try RateLimitsParser.parse(
            limitsResult: result,
            accountResult: nil,
            executable: codex,
            fetchedAt: Date(timeIntervalSince1970: 1_900_000_000)
        )

        XCTAssertNil(snapshot.defaultBucket?.window(.fiveHour))
        XCTAssertEqual(snapshot.defaultBucket?.window(.weekly)?.remainingPercent, 79)
        XCTAssertEqual(snapshot.planType, "pro")
    }

    func testParserCreatesDefaultBucketFromLegacyOnlyResponse() throws {
        let result: [String: Any] = [
            "rateLimits": [
                "limitId": "legacy-default",
                "planType": "prolite",
                "primary": NSNull(),
                "secondary": ["usedPercent": 9, "windowDurationMins": 10_080]
            ]
        ]

        let snapshot = try parse(result)

        XCTAssertEqual(snapshot.defaultLimitID, "legacy-default")
        XCTAssertEqual(snapshot.buckets.count, 1)
        XCTAssertEqual(snapshot.defaultBucket?.window(.weekly)?.usedPercent, 9)
        XCTAssertEqual(snapshot.planType, "prolite")
        XCTAssertEqual(snapshot.displayName(for: try XCTUnwrap(snapshot.defaultBucket)), "Codex")
    }

    func testParserKeepsCurrentCodexAndSparkBucketsSeparate() throws {
        let result: [String: Any] = [
            "rateLimits": [
                "limitId": "opaque-default",
                "planType": "legacy-plan",
                "primary": NSNull(),
                "secondary": ["usedPercent": 70, "windowDurationMins": 10_080]
            ],
            "rateLimitsByLimitId": [
                "opaque-default": [
                    "limitId": "embedded-id-must-not-win",
                    "planType": "pro",
                    "primary": NSNull(),
                    "secondary": ["usedPercent": 40, "windowDurationMins": 10_080]
                ],
                "model-special": [
                    "limitName": "Spark",
                    "planType": "pro",
                    "primary": ["usedPercent": 21, "windowDurationMins": 300],
                    "secondary": ["usedPercent": 16, "windowDurationMins": 10_080]
                ],
                "unnamed-model": [
                    "primary": ["usedPercent": 99, "windowDurationMins": 300]
                ]
            ]
        ]

        let snapshot = try parse(result)

        XCTAssertEqual(snapshot.defaultLimitID, "opaque-default")
        XCTAssertEqual(Set(snapshot.buckets.map(\.limitID)), [
            "opaque-default", "model-special", "unnamed-model"
        ])
        XCTAssertEqual(snapshot.displayableBuckets.map(\.limitID), [
            "opaque-default", "model-special"
        ])
        XCTAssertNil(snapshot.defaultBucket?.window(.fiveHour))
        XCTAssertEqual(snapshot.defaultBucket?.window(.weekly)?.usedPercent, 40)
        let spark = try XCTUnwrap(snapshot.bucket(id: "model-special"))
        XCTAssertEqual(spark.limitName, "Spark")
        XCTAssertEqual(spark.window(.fiveHour)?.usedPercent, 21)
        XCTAssertEqual(spark.window(.weekly)?.usedPercent, 16)
    }

    func testParserMapBucketWinsConflictsAndLegacyFillsMissingWindow() throws {
        let result: [String: Any] = [
            "rateLimits": [
                "limitId": "default-v2",
                "limitName": "Legacy Name",
                "planType": "legacy-plan",
                "primary": ["usedPercent": 20, "windowDurationMins": 300],
                "secondary": ["usedPercent": 99, "windowDurationMins": 10_080]
            ],
            "rateLimitsByLimitId": [
                "default-v2": [
                    "limitName": "Current Name",
                    "planType": "map-plan",
                    "primary": ["usedPercent": 30, "windowDurationMins": 10_080]
                ]
            ]
        ]

        let bucket = try XCTUnwrap(try parse(result).defaultBucket)

        XCTAssertEqual(bucket.limitName, "Current Name")
        XCTAssertEqual(bucket.planType, "map-plan")
        XCTAssertEqual(bucket.window(.fiveHour)?.usedPercent, 20)
        XCTAssertEqual(bucket.window(.weekly)?.usedPercent, 30)
    }

    func testParserRetainsEmptyDefaultWhenNamedExtraBucketHasQuota() throws {
        let result: [String: Any] = [
            "rateLimits": [
                "limitId": "default-empty",
                "planType": "pro",
                "primary": NSNull(),
                "secondary": ["usedPercent": 90, "windowDurationMins": 1_440]
            ],
            "rateLimitsByLimitId": [
                "default-empty": [
                    "planType": "pro",
                    "primary": NSNull(),
                    "secondary": NSNull()
                ],
                "model-special": [
                    "limitName": "Spark",
                    "planType": "pro",
                    "primary": ["usedPercent": 55, "windowDurationMins": 300]
                ]
            ]
        ]

        let snapshot = try parse(result)

        XCTAssertEqual(snapshot.defaultLimitID, "default-empty")
        XCTAssertEqual(snapshot.defaultBucket?.windows, [])
        XCTAssertEqual(snapshot.displayableBuckets.map(\.limitID), [
            "default-empty", "model-special"
        ])
        XCTAssertEqual(snapshot.automaticResolvedWindow?.bucket.limitID, "model-special")
    }

    func testParserPreservesOpaqueMapKeyWithoutNormalization() throws {
        let opaqueID = "  model/special v2  "
        let result: [String: Any] = [
            "rateLimits": [
                "limitId": "default-v2",
                "primary": ["usedPercent": 10, "windowDurationMins": 10_080]
            ],
            "rateLimitsByLimitId": [
                opaqueID: [
                    "limitId": "embedded-value",
                    "limitName": "Spark",
                    "primary": ["usedPercent": 30, "windowDurationMins": 300]
                ]
            ]
        ]

        let snapshot = try parse(result)

        XCTAssertNotNil(snapshot.bucket(id: opaqueID))
        XCTAssertNil(snapshot.bucket(id: opaqueID.trimmingCharacters(in: .whitespaces)))
    }

    func testParserIgnoresMalformedAndUnknownWindowsWithoutDroppingValidSibling() throws {
        let result: [String: Any] = [
            "rateLimits": [
                "limitId": "default-v2",
                "primary": ["usedPercent": "not-a-number", "windowDurationMins": 300],
                "secondary": [
                    "usedPercent": "21",
                    "windowDurationMins": "10080",
                    "resetsAt": "2000000000"
                ]
            ],
            "rateLimitsByLimitId": [
                "unknown-only": [
                    "limitName": "Future Model",
                    "primary": ["usedPercent": 90, "windowDurationMins": 1_440]
                ]
            ]
        ]

        let snapshot = try parse(result)

        XCTAssertEqual(snapshot.buckets.map(\.limitID), ["default-v2"])
        XCTAssertNil(snapshot.defaultBucket?.window(.fiveHour))
        XCTAssertEqual(snapshot.defaultBucket?.window(.weekly)?.usedPercent, 21)
        XCTAssertEqual(
            snapshot.defaultBucket?.window(.weekly)?.resetsAt,
            Date(timeIntervalSince1970: 2_000_000_000)
        )
    }

    func testDuplicateWindowKindsKeepMostConstrainedCandidate() {
        let windows = RateLimitsParser.classifiedWindows(in: [
            "primary": ["usedPercent": 20, "windowDurationMins": 300],
            "secondary": ["usedPercent": 80, "windowDurationMins": 301]
        ])

        XCTAssertEqual(windows.count, 1)
        XCTAssertEqual(windows.first?.kind, .fiveHour)
        XCTAssertEqual(windows.first?.usedPercent, 80)
        XCTAssertEqual(windows.first?.windowMinutes, 301)
    }

    func testParserDistinguishesAValidUnsupportedWindowFromMissingQuota() {
        let result: [String: Any] = [
            "rateLimits": [
                "limitId": "default-v2",
                "primary": NSNull(),
                "secondary": ["usedPercent": 90, "windowDurationMins": 1_440]
            ],
            "rateLimitsByLimitId": [
                "model-special": [
                    "limitName": "Spark",
                    "primary": ["usedPercent": "invalid", "windowDurationMins": 300]
                ]
            ]
        ]

        XCTAssertThrowsError(try parse(result)) { error in
            XCTAssertEqual(error as? ConnectionIssue, .unsupportedQuotaWindow)
        }
        XCTAssertThrowsError(try parse(["rateLimits": ["secondary": NSNull()]])) {
            XCTAssertEqual($0 as? ConnectionIssue, .quotaUnavailable)
        }
    }

    func testUnrecognizedDurationsNeverBecomeSelectableQuotaOrGetLostInQuotaOnlyMode() throws {
        for minutes in [15, 60] {
            let snapshot = try parse([
                "rateLimits": ["secondary": ["usedPercent": 18, "windowDurationMins": 10_080]],
                "rateLimitsByLimitId": ["codex": [
                    "primary": ["usedPercent": 99, "windowDurationMins": minutes]
                ]]
            ])
            XCTAssertEqual(snapshot.removingAccount().unsupportedWindowMinutes, minutes)
            XCTAssertEqual(snapshot.automaticResolvedWindow?.window.kind, .weekly)
            XCTAssertEqual(snapshot.defaultBucket?.windows.count, 1)
            XCTAssertEqual(snapshot.automaticResolvedWindow?.window.remainingPercent, 82)
        }
    }

    func testMalformedNewWindowDoesNotTriggerCompatibilityNotice() throws {
        for value: Any in [true, -1, 0, 60.5, "60", NSNull()] {
            let snapshot = try parse(["rateLimits": [
                "primary": ["usedPercent": 90, "windowDurationMins": value],
                "secondary": ["usedPercent": 20, "windowDurationMins": 10_080]
            ]])
            XCTAssertNil(snapshot.unsupportedWindowMinutes)
        }
    }

    func testParserThrowsWhenOnlyUnnamedExtraBucketHasQuota() {
        let result: [String: Any] = [
            "rateLimits": [
                "limitId": "default-empty",
                "primary": NSNull(),
                "secondary": NSNull()
            ],
            "rateLimitsByLimitId": [
                "unnamed-extra": [
                    "primary": ["usedPercent": 12, "windowDurationMins": 300]
                ]
            ]
        ]

        XCTAssertThrowsError(try parse(result)) { error in
            XCTAssertEqual(error as? ConnectionIssue, .quotaUnavailable)
        }
    }

    func testWindowDurationClassification() {
        XCTAssertEqual(RateLimitsParser.kind(for: 300), .fiveHour)
        XCTAssertEqual(RateLimitsParser.kind(for: 10_080), .weekly)
        XCTAssertNil(RateLimitsParser.kind(for: 1_440))
    }

    func testResetAndRelativeAgeFormatting() {
        let now = Date(timeIntervalSince1970: 1_000)
        XCTAssertEqual(
            QuotaFormatting.resetCountdown(to: nil, now: now),
            .unavailable
        )
        XCTAssertEqual(
            QuotaFormatting.resetCountdown(to: now.addingTimeInterval(-1), now: now),
            .minutes(0)
        )
        XCTAssertEqual(
            QuotaFormatting.resetCountdown(to: now.addingTimeInterval(90), now: now),
            .minutes(1)
        )
        XCTAssertEqual(
            QuotaFormatting.resetCountdown(to: now.addingTimeInterval(3_600), now: now),
            .hours(1, 0)
        )
        XCTAssertEqual(
            QuotaFormatting.resetCountdown(to: now.addingTimeInterval(9_000), now: now),
            .hours(2, 30)
        )
        XCTAssertEqual(
            QuotaFormatting.resetCountdown(to: now.addingTimeInterval(86_400), now: now),
            .days(1, 0)
        )
        XCTAssertEqual(
            QuotaFormatting.resetCountdown(
                to: now.addingTimeInterval(2 * 86_400 + 5 * 3_600),
                now: now
            ),
            .days(2, 5)
        )
        XCTAssertEqual(QuotaFormatting.relativeAge(since: now, now: now), .justNow)
        XCTAssertEqual(
            QuotaFormatting.relativeAge(since: now, now: now.addingTimeInterval(59)),
            .justNow
        )
        XCTAssertEqual(
            QuotaFormatting.relativeAge(since: now, now: now.addingTimeInterval(60)),
            .minutes(1)
        )
        XCTAssertEqual(
            QuotaFormatting.relativeAge(since: now, now: now.addingTimeInterval(3_599)),
            .minutes(59)
        )
        XCTAssertEqual(
            QuotaFormatting.relativeAge(since: now, now: now.addingTimeInterval(3_600)),
            .hours(1)
        )
        XCTAssertEqual(
            QuotaFormatting.relativeAge(since: now, now: now.addingTimeInterval(86_400)),
            .days(1)
        )
        XCTAssertEqual(
            QuotaFormatting.relativeAge(since: now.addingTimeInterval(1), now: now),
            .justNow
        )
    }

    func testAbsoluteResetIncludesLocalizedDateMinuteAndOffset() throws {
        let reset = try resetUTCDate(2026, 8, 28, hour: 15, minute: 7, second: 49)
        let timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let cases: [(locale: String, included: [String], excluded: [String])] = [
            ("en_US", ["Aug", "28", "2026", "3:07", "PM"], ["15:07"]),
            ("en_GB", ["28", "Aug", "2026", "15:07"], ["AM", "PM"]),
            ("zh_Hans_CN", ["2026年", "8月", "28日", "15:07"], ["AM", "PM"])
        ]

        for item in cases {
            let result = try XCTUnwrap(QuotaFormatting.absoluteReset(
                to: reset,
                locale: Locale(identifier: item.locale),
                calendar: Calendar(identifier: .gregorian),
                timeZone: timeZone
            ))
            for fragment in item.included {
                XCTAssertTrue(result.contains(fragment), "\(item.locale): \(result)")
            }
            for fragment in item.excluded {
                XCTAssertFalse(result.contains(fragment), "\(item.locale): \(result)")
            }
            XCTAssertTrue(result.hasSuffix("(UTC+00:00)"), result)
            XCTAssertFalse(result.contains(":49"), "Seconds must not be displayed: \(result)")
        }
    }

    func testAbsoluteResetRetainsPastDateAndLeavesCountdownClamped() throws {
        let now = try resetUTCDate(2026, 8, 28, hour: 15, minute: 7, second: 49)
        let past = now.addingTimeInterval(-90)
        let future = now.addingTimeInterval(90)
        let locale = Locale(identifier: "en_GB")
        let calendar = Calendar(identifier: .gregorian)
        let timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))

        XCTAssertNil(QuotaFormatting.absoluteReset(
            to: nil, locale: locale, calendar: calendar, timeZone: timeZone
        ))
        XCTAssertEqual(QuotaFormatting.resetCountdown(to: nil, now: now), .unavailable)
        let pastText = try XCTUnwrap(QuotaFormatting.absoluteReset(
            to: past, locale: locale, calendar: calendar, timeZone: timeZone
        ))
        let futureText = try XCTUnwrap(QuotaFormatting.absoluteReset(
            to: future, locale: locale, calendar: calendar, timeZone: timeZone
        ))

        XCTAssertTrue(pastText.contains("28 Aug 2026"), pastText)
        XCTAssertTrue(pastText.contains("15:06"), pastText)
        XCTAssertTrue(futureText.contains("15:09"), futureText)
        XCTAssertNotEqual(pastText, futureText)
        XCTAssertEqual(QuotaFormatting.resetCountdown(to: past, now: now), .minutes(0))
        XCTAssertEqual(QuotaFormatting.resetCountdown(to: future, now: now), .minutes(1))
    }

    func testAbsoluteResetNinetySecondsCrossesCalendarYear() throws {
        let now = try resetUTCDate(2026, 12, 31, hour: 23, minute: 59, second: 30)
        let reset = now.addingTimeInterval(90)
        let timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let result = try XCTUnwrap(QuotaFormatting.absoluteReset(
            to: reset,
            locale: Locale(identifier: "en_GB"),
            calendar: Calendar(identifier: .gregorian),
            timeZone: timeZone
        ))

        XCTAssertTrue(result.contains("1 Jan 2027"), result)
        XCTAssertTrue(result.contains("00:01"), result)
        XCTAssertFalse(result.contains("2026"), "Use calendar year, not week-based year")
        XCTAssertTrue(result.hasSuffix("(UTC+00:00)"), result)
        XCTAssertEqual(QuotaFormatting.resetCountdown(to: reset, now: now), .minutes(1))
    }

    func testAbsoluteResetCrossesDayMonthAndYearInInjectedTimeZone() throws {
        let timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 14 * 3_600))
        let cases: [(month: Int, day: Int, expectedDay: String, monthName: String, year: String)] = [
            (8, 28, "29", "Aug", "2026"),
            (8, 31, "1", "Sep", "2026"),
            (12, 31, "1", "Jan", "2027")
        ]

        for item in cases {
            let reset = try resetUTCDate(2026, item.month, item.day, hour: 12, minute: 34)
            let result = try XCTUnwrap(QuotaFormatting.absoluteReset(
                to: reset,
                locale: Locale(identifier: "en_GB"),
                calendar: Calendar(identifier: .gregorian),
                timeZone: timeZone
            ))
            XCTAssertEqual(String(result.prefix { $0.isNumber }), item.expectedDay, result)
            // CLDR versions may abbreviate September as Sep or Sept.
            XCTAssertTrue(result.contains(item.monthName), result)
            XCTAssertTrue(result.contains(item.year), result)
            XCTAssertTrue(result.contains("02:34"), result)
            XCTAssertTrue(result.hasSuffix("(UTC+14:00)"), result)
        }
    }

    func testAbsoluteResetNormalizesCalendarTimeZoneWithoutChangingCaller() throws {
        let reset = try resetUTCDate(2026, 8, 28, hour: 23, minute: 40, second: 49)
        let displayTimeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Kathmandu"))
        let originalTimeZone = try XCTUnwrap(TimeZone(secondsFromGMT: -8 * 3_600))
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "zh_Hans_CN")
        calendar.timeZone = originalTimeZone
        let originalCalendar = calendar
        let locale = Locale(identifier: "en_GB")
        let result = try XCTUnwrap(QuotaFormatting.absoluteReset(
            to: reset, locale: locale, calendar: calendar, timeZone: displayTimeZone
        ))

        XCTAssertTrue(result.contains("29 Aug 2026"), result)
        XCTAssertTrue(result.contains("05:25"), result)
        XCTAssertTrue(result.hasSuffix("(UTC+05:45)"), result)
        XCTAssertEqual(calendar, originalCalendar)
        calendar.locale = locale
        calendar.timeZone = displayTimeZone
        XCTAssertEqual(result, QuotaFormatting.absoluteReset(
            to: reset, locale: locale, calendar: calendar, timeZone: displayTimeZone
        ))
    }

    func testAbsoluteResetDistinguishesBothDaylightSavingTransitions() throws {
        let timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let cases: [(month: Int, day: Int, hour: Int, minute: Int, time: String, zone: String)] = [
            (3, 8, 9, 59, "01:59", "UTC-08:00"),
            (3, 8, 10, 0, "03:00", "UTC-07:00"),
            (11, 1, 8, 30, "01:30", "UTC-07:00"),
            (11, 1, 9, 30, "01:30", "UTC-08:00")
        ]
        var results: [String] = []

        for item in cases {
            let reset = try resetUTCDate(
                2026, item.month, item.day, hour: item.hour, minute: item.minute, second: 49
            )
            let result = try XCTUnwrap(QuotaFormatting.absoluteReset(
                to: reset,
                locale: Locale(identifier: "en_GB"),
                calendar: Calendar(identifier: .gregorian),
                timeZone: timeZone
            ))
            XCTAssertTrue(result.contains("2026"), result)
            XCTAssertTrue(result.contains(item.time), result)
            XCTAssertTrue(result.hasSuffix("(\(item.zone))"), result)
            XCTAssertFalse(result.contains(":49"), result)
            results.append(result)
        }

        // Both fall-back instants read 01:30 locally; the offset keeps them unambiguous.
        XCTAssertNotEqual(results[2], results[3])
    }

    func testAbsoluteResetUsesTargetOffsetRatherThanReferenceDateOffset() throws {
        let now = try resetUTCDate(2026, 1, 15, hour: 12)
        let reset = try resetUTCDate(2026, 7, 15, hour: 12)
        let timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let result = try XCTUnwrap(QuotaFormatting.absoluteReset(
            to: reset,
            locale: Locale(identifier: "en_GB"),
            calendar: Calendar(identifier: .gregorian),
            timeZone: timeZone
        ))

        XCTAssertEqual(timeZone.secondsFromGMT(for: now), -8 * 3_600)
        XCTAssertEqual(timeZone.secondsFromGMT(for: reset), -7 * 3_600)
        XCTAssertTrue(result.contains("15 Jul 2026"), result)
        XCTAssertTrue(result.contains("05:00"), result)
        XCTAssertTrue(result.hasSuffix("(UTC-07:00)"), result)
        XCTAssertFalse(result.contains("UTC-08:00"), result)
    }

    func testAbsoluteResetDoesNotReusePreviousLocaleOrTimeZone() throws {
        let reset = try resetUTCDate(2026, 8, 28, hour: 15, minute: 7)
        let utc = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let kathmandu = try XCTUnwrap(TimeZone(identifier: "Asia/Kathmandu"))
        let calendar = Calendar(identifier: .gregorian)
        let english = QuotaFormatting.absoluteReset(
            to: reset, locale: Locale(identifier: "en_US"), calendar: calendar, timeZone: utc
        )
        let chinese = try XCTUnwrap(QuotaFormatting.absoluteReset(
            to: reset,
            locale: Locale(identifier: "zh_Hans_CN"),
            calendar: calendar,
            timeZone: kathmandu
        ))

        XCTAssertTrue(chinese.contains("2026年8月28日"), chinese)
        XCTAssertTrue(chinese.contains("20:52"), chinese)
        XCTAssertTrue(chinese.hasSuffix("(UTC+05:45)"), chinese)
        XCTAssertEqual(english, QuotaFormatting.absoluteReset(
            to: reset, locale: Locale(identifier: "en_US"), calendar: calendar, timeZone: utc
        ))
    }

    func testResetPresentationUsesSharedFormatterAndLocalizedCountdown() throws {
        let now = try resetUTCDate(2026, 8, 28, hour: 15, minute: 7, second: 49)
        let reset = now.addingTimeInterval(2 * 3_600 + 30 * 60)
        let timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Kathmandu"))
        let calendar = Calendar(identifier: .gregorian)
        let cases: [(LanguagePreference, String, String, String, String, String)] = [
            (.english, "en", "en_US", "2h 30m", "Reset: ", "Resets in 2 hours, 30 minutes"),
            (.simplifiedChinese, "zh-Hans", "zh_Hans_CN", "2时30分", "重置时间：", "2 小时 30 分钟后重置")
        ]

        for (language, resource, localeID, countdown, prefix, relativeLabel) in cases {
            let bundle = try localizationBundle(resource)
            let locale = Locale(identifier: localeID)
            let timestamp = try XCTUnwrap(QuotaFormatting.absoluteReset(
                to: reset, locale: locale, calendar: calendar, timeZone: timeZone
            ))
            let presentation = QuotaResetPresentation(
                resetsAt: reset,
                now: now,
                language: language,
                locale: locale,
                calendar: calendar,
                timeZone: timeZone,
                bundle: bundle
            )

            XCTAssertEqual(presentation.countdown, countdown)
            XCTAssertEqual(presentation.absolute, prefix + timestamp)
            XCTAssertTrue(presentation.absolute.contains("2026"))
            XCTAssertTrue(presentation.absolute.hasSuffix("(UTC+05:45)"))
            XCTAssertEqual(presentation.accessibilityLabel, relativeLabel + ", " + presentation.absolute)
            XCTAssertTrue(presentation.accessibilityLabel.contains(timestamp))
            XCTAssertFalse(presentation.accessibilityLabel.contains(":49"))
        }
    }

    func testResetPresentationWithNilDateDoesNotInventTime() throws {
        let now = try resetUTCDate(2026, 8, 28, hour: 15, minute: 7)
        let timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let cases: [(LanguagePreference, String, String, String)] = [
            (.english, "en", "en_US", "Reset time unavailable"),
            (.simplifiedChinese, "zh-Hans", "zh_Hans_CN", "重置时间不可用")
        ]

        for (language, resource, localeID, unavailable) in cases {
            let presentation = QuotaResetPresentation(
                resetsAt: nil,
                now: now,
                language: language,
                locale: Locale(identifier: localeID),
                calendar: Calendar(identifier: .gregorian),
                timeZone: timeZone,
                bundle: try localizationBundle(resource)
            )

            XCTAssertEqual(presentation.countdown, "--")
            XCTAssertEqual(presentation.absolute, unavailable)
            XCTAssertEqual(presentation.accessibilityLabel, unavailable)
            XCTAssertFalse(presentation.accessibilityLabel.contains("2026"))
            XCTAssertFalse(presentation.accessibilityLabel.contains("UTC"))
        }
    }

    func testResetPresentationPastDateKeepsAbsoluteTimeAndZeroCountdown() throws {
        let now = try resetUTCDate(2026, 8, 28, hour: 15, minute: 7)
        let past = try resetUTCDate(2026, 8, 27, hour: 9, minute: 13)
        let timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let calendar = Calendar(identifier: .gregorian)
        let cases: [(LanguagePreference, String, String, String, String)] = [
            (.english, "en", "en_GB", "0m", "Resets in 0 minutes"),
            (.simplifiedChinese, "zh-Hans", "zh_Hans_CN", "0分", "0 分钟后重置")
        ]

        for (language, resource, localeID, countdown, relativeLabel) in cases {
            let locale = Locale(identifier: localeID)
            let timestamp = try XCTUnwrap(QuotaFormatting.absoluteReset(
                to: past, locale: locale, calendar: calendar, timeZone: timeZone
            ))
            let presentation = QuotaResetPresentation(
                resetsAt: past,
                now: now,
                language: language,
                locale: locale,
                calendar: calendar,
                timeZone: timeZone,
                bundle: try localizationBundle(resource)
            )

            XCTAssertEqual(presentation.countdown, countdown)
            XCTAssertTrue(presentation.absolute.contains(timestamp))
            XCTAssertTrue(presentation.absolute.contains("27"))
            XCTAssertTrue(presentation.absolute.contains("09:13"))
            XCTAssertTrue(presentation.absolute.hasSuffix("(UTC+00:00)"))
            XCTAssertEqual(presentation.accessibilityLabel, relativeLabel + ", " + presentation.absolute)
        }
    }

    func testQuotaSummaryIncludesSharedResetWithoutIdentityOrOpaqueIDs() throws {
        let now = try resetUTCDate(2026, 8, 28, hour: 15, minute: 7)
        let reset = now.addingTimeInterval(2 * 3_600 + 30 * 60)
        let timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let calendar = Calendar(identifier: .gregorian)
        let opaqueID = "synthetic-private-limit-id"
        let email = "private@example.com"
        let executablePath = "/synthetic-fixture/private-codex"
        let quota = QuotaWindowSnapshot(
            kind: .weekly, usedPercent: 68, windowMinutes: 10_080, resetsAt: reset
        )
        // Metadata is synthetic data only; this fixture never reads a path or launches a process.
        let snapshot = QuotaSnapshot(
            buckets: [bucket(opaqueID, windows: [quota])],
            defaultLimitID: opaqueID,
            fetchedAt: now,
            account: AccountSummary(type: "SYNTHETIC_ACCOUNT_TYPE", email: email, planType: "pro"),
            codex: LocatedCodex(
                executableURL: URL(fileURLWithPath: executablePath),
                version: "SYNTHETIC_CODEX_VERSION",
                source: .manual
            )
        )
        let resolved = try XCTUnwrap(snapshot.resolved(.defaultBucket(.weekly)))
        let status = StatusPresentation(
            remainingPercent: resolved.window.remainingPercent,
            connectionState: .connected,
            isRefreshing: false,
            lastSuccessfulFetch: now
        )
        let cases: [(LanguagePreference, String, String, String, String)] = [
            (.english, "en", "en_US", "Weekly quota", "32% remaining"),
            (.simplifiedChinese, "zh-Hans", "zh_Hans_CN", "每周额度", "剩余 32%")
        ]

        for (language, resource, localeID, windowLabel, quotaLabel) in cases {
            let bundle = try localizationBundle(resource)
            let locale = Locale(identifier: localeID)
            let sharedReset = QuotaResetPresentation(
                resetsAt: resolved.window.resetsAt,
                now: now,
                language: language,
                locale: locale,
                calendar: calendar,
                timeZone: timeZone,
                bundle: bundle
            )
            let label = StatusAccessibilityString.quotaSummary(
                bucketName: snapshot.displayName(for: resolved.bucket),
                window: resolved.window,
                presentation: status,
                now: now,
                language: language,
                locale: locale,
                calendar: calendar,
                timeZone: timeZone,
                bundle: bundle
            )

            XCTAssertTrue(label.hasPrefix("Codex, \(windowLabel), \(quotaLabel), "), label)
            XCTAssertTrue(label.contains(sharedReset.accessibilityLabel), label)
            for hiddenValue in [
                opaqueID, email, executablePath, "SYNTHETIC_ACCOUNT_TYPE", "SYNTHETIC_CODEX_VERSION"
            ] {
                XCTAssertFalse(label.contains(hiddenValue), label)
            }
        }
    }

    func testPopoverTitleIncludesRemainingPercentAndPlaceholder() {
        XCTAssertEqual(
            QuotaFormatting.popoverTitle(
                bucketName: "Codex",
                planType: "prolite",
                remainingPercent: 79
            ),
            "Codex · Prolite · 79% left"
        )
        XCTAssertEqual(
            QuotaFormatting.popoverTitle(
                bucketName: "Spark",
                planType: nil,
                remainingPercent: nil
            ),
            "Spark · -- left"
        )
        XCTAssertEqual(QuotaFormatting.shortBucketName("   "), "Codex")
        XCTAssertEqual(
            QuotaFormatting.shortBucketName("A very long future model quota name", limit: 12),
            "A very long…"
        )
        XCTAssertEqual(
            QuotaFormatting.popoverTitle(
                bucketName: "GPT-5.3-Codex-Spark-Experimental-Preview-With-A-Very-Long-Name",
                planType: "pro",
                remainingPercent: 56
            ),
            "GPT-5.3-Codex-Spark… · Pro · 56% left"
        )
    }

    func testPopoverTitleTracksAutomaticFiveHourAndWeeklyWindows() {
        let snapshot = snapshot(
            defaultLimitID: "default-v2",
            buckets: [
                bucket(
                    "default-v2",
                    plan: "pro",
                    windows: [window(.fiveHour, used: 21), window(.weekly, used: 40)]
                )
            ]
        )

        let expectations: [(MenuBarQuotaSelection, String)] = [
            (.automatic, "Codex · Pro · 60% left"),
            (.defaultBucket(.fiveHour), "Codex · Pro · 79% left"),
            (.defaultBucket(.weekly), "Codex · Pro · 60% left")
        ]

        for (selection, expectedTitle) in expectations {
            let displayedWindow = snapshot.resolved(selection)?.window
            XCTAssertEqual(
                QuotaFormatting.popoverTitle(
                    bucketName: "Codex",
                    planType: snapshot.planType,
                    remainingPercent: displayedWindow?.remainingPercent
                ),
                expectedTitle
            )
        }
    }

    func testPopoverTitleAndResetCountdownRespectLanguage() throws {
        let english = try localizationBundle("en")
        let simplifiedChinese = try localizationBundle("zh-Hans")

        XCTAssertEqual(
            QuotaFormatting.popoverTitle(
                bucketName: "Codex",
                planType: "pro",
                remainingPercent: 32,
                language: .english,
                bundle: english
            ),
            "Codex · Pro · 32% left"
        )
        XCTAssertEqual(
            QuotaFormatting.popoverTitle(
                bucketName: "Codex",
                planType: "pro",
                remainingPercent: 32,
                language: .simplifiedChinese,
                bundle: simplifiedChinese
            ),
            "Codex · Pro · 剩余 32%"
        )
        XCTAssertEqual(
            QuotaLocalizedString.resetCountdown(
                .hours(2, 30),
                language: .english,
                bundle: english
            ),
            "2h 30m"
        )
        XCTAssertEqual(
            QuotaLocalizedString.resetCountdown(
                .hours(2, 30),
                language: .simplifiedChinese,
                bundle: simplifiedChinese
            ),
            "2时30分"
        )
        XCTAssertEqual(
            QuotaLocalizedString.resetCountdown(
                .days(2, 5),
                language: .simplifiedChinese,
                bundle: simplifiedChinese
            ),
            "2天5时"
        )
        XCTAssertEqual(
            QuotaLocalizedString.resetCountdown(
                .minutes(9),
                language: .simplifiedChinese,
                bundle: simplifiedChinese
            ),
            "9分"
        )
        XCTAssertEqual(
            QuotaLocalizedString.resetCountdown(
                .days(2, 5),
                language: .english,
                bundle: english
            ),
            "2d 5h"
        )
        XCTAssertEqual(
            QuotaLocalizedString.accessibilityResetCountdown(
                .hours(1, 1),
                language: .english,
                bundle: english
            ),
            "1 hour, 1 minute"
        )
        XCTAssertEqual(
            QuotaLocalizedString.accessibilityResetCountdown(
                .days(2, 5),
                language: .simplifiedChinese,
                bundle: simplifiedChinese
            ),
            "2 天 5 小时"
        )
        XCTAssertEqual(
            QuotaLocalizedString.accessibilityResetCountdown(
                .hours(1, 1),
                language: .system,
                bundle: simplifiedChinese
            ),
            "1 小时 1 分钟"
        )
        XCTAssertNil(
            QuotaLocalizedString.accessibilityResetCountdown(
                .unavailable,
                language: .english,
                bundle: english
            )
        )
    }

    func testWeeklyLabelsAreLocalized() throws {
        let english = try localizationBundle("en")
        let simplifiedChinese = try localizationBundle("zh-Hans")

        XCTAssertEqual(
            english.localizedString(forKey: "quota.weeklyShort", value: nil, table: nil),
            "Weekly"
        )
        XCTAssertEqual(
            english.localizedString(forKey: "display.weekly", value: nil, table: nil),
            "Weekly"
        )
        XCTAssertEqual(
            simplifiedChinese.localizedString(forKey: "quota.weeklyShort", value: nil, table: nil),
            "每周"
        )
    }

    func testDashboardAdditionsAreLocalized() throws {
        let english = try localizationBundle("en")
        let simplifiedChinese = try localizationBundle("zh-Hans")

        XCTAssertEqual(
            english.localizedString(forKey: "dashboard.about", value: nil, table: nil),
            "About Codex94"
        )
        XCTAssertEqual(
            english.localizedString(forKey: "display.dashboardWindowSize", value: nil, table: nil),
            "Dashboard window size"
        )
        XCTAssertEqual(
            simplifiedChinese.localizedString(forKey: "dashboard.about", value: nil, table: nil),
            "关于 Codex94"
        )
        XCTAssertEqual(
            simplifiedChinese.localizedString(
                forKey: "display.dashboardWindowSize",
                value: nil,
                table: nil
            ),
            "仪表盘窗口尺寸"
        )
        XCTAssertEqual(
            simplifiedChinese.localizedString(forKey: "theme.dark", value: nil, table: nil),
            "深色"
        )
        XCTAssertEqual(
            simplifiedChinese.localizedString(forKey: "theme.light", value: nil, table: nil),
            "浅色"
        )
    }

    func testMultiBucketControlsAreLocalized() throws {
        let english = try localizationBundle("en")
        let simplifiedChinese = try localizationBundle("zh-Hans")

        let expectations: [(String, String, String)] = [
            ("display.label", "Menu bar quota", "菜单栏额度"),
            ("quota.model", "Quota model", "额度模型"),
            ("display.savedQuota", "Saved quota", "已保存额度"),
            (
                "display.selectionUnavailable",
                "Saved quota unavailable; showing Auto",
                "已保存额度暂不可用；当前显示自动"
            )
        ]

        for (key, englishValue, chineseValue) in expectations {
            XCTAssertEqual(
                english.localizedString(forKey: key, value: nil, table: nil),
                englishValue
            )
            XCTAssertEqual(
                simplifiedChinese.localizedString(forKey: key, value: nil, table: nil),
                chineseValue
            )
        }
    }

    func testStatusAndFreshnessSemanticLabelsAreLocalized() throws {
        let english = try localizationBundle("en")
        let simplifiedChinese = try localizationBundle("zh-Hans")

        let expectations: [(String, String, String)] = [
            ("status.cached", "Cached data", "缓存数据"),
            ("status.refreshing.help", "Refreshing quota data", "正在刷新额度数据"),
            ("status.cached.help", "Showing cached quota data", "正在显示缓存额度数据"),
            ("status.unavailable.help", "Quota connection unavailable", "额度连接不可用"),
            ("accessibility.quotaWindow.fiveHour", "5-hour quota", "5 小时额度"),
            ("accessibility.quotaWindow.weekly", "Weekly quota", "每周额度"),
            ("accessibility.remainingPercent %@", "%@ remaining", "剩余 %@"),
            ("accessibility.resets %@", "Resets in %@", "%@后重置"),
            ("accessibility.unavailableQuota", "Quota unavailable", "额度不可用"),
            ("quota.remaining %@", "%@ left", "剩余 %@"),
            ("quota.reset.days %@ %@", "%@d %@h", "%@天%@时"),
            ("quota.reset.hours %@ %@", "%@h %@m", "%@时%@分"),
            ("quota.reset.minutes %@", "%@m", "%@分"),
            ("accessibility.duration.minute %@", "%@ minute", "%@ 分钟"),
            ("accessibility.duration.minutes %@", "%@ minutes", "%@ 分钟"),
            ("accessibility.duration.hour %@", "%@ hour", "%@ 小时"),
            ("accessibility.duration.hours %@", "%@ hours", "%@ 小时"),
            ("accessibility.duration.day %@", "%@ day", "%@ 天"),
            ("accessibility.duration.days %@", "%@ days", "%@ 天"),
            ("accessibility.duration.separator", ", ", " "),
            ("freshness.updated.justNow", "updated just now", "刚刚更新"),
            ("freshness.updated %@", "updated %@ ago", "%@前更新"),
            ("freshness.lastSuccess.justNow", "last success just now", "上次成功就在刚刚"),
            ("freshness.lastSuccess %@", "last success %@ ago", "上次成功于 %@前"),
            ("freshness.noSuccessfulData", "no successful data", "暂无成功数据"),
            ("freshness.noSuccessfulDataYet", "no successful data yet", "尚无成功数据"),
            ("freshness.age.minutes %@", "%@m", "%@ 分钟"),
            ("freshness.age.hours %@", "%@h", "%@ 小时"),
            ("freshness.age.days %@", "%@d", "%@ 天"),
            (
                "accessibility.freshness.updated.justNow",
                "updated just now",
                "刚刚更新"
            ),
            (
                "accessibility.freshness.updated %@",
                "updated %@ ago",
                "%@前更新"
            ),
            (
                "accessibility.freshness.lastSuccess.justNow",
                "last success just now",
                "上次成功就在刚刚"
            ),
            (
                "accessibility.freshness.lastSuccess %@",
                "last success %@ ago",
                "上次成功于 %@前"
            ),
            (
                "accessibility.freshness.noSuccessfulData",
                "no successful data",
                "暂无成功数据"
            ),
            (
                "accessibility.freshness.noSuccessfulDataYet",
                "no successful data yet",
                "尚无成功数据"
            ),
            ("accessibility.freshness.age.minute %@", "%@ minute", "%@ 分钟"),
            ("accessibility.freshness.age.minutes %@", "%@ minutes", "%@ 分钟"),
            ("accessibility.freshness.age.hour %@", "%@ hour", "%@ 小时"),
            ("accessibility.freshness.age.hours %@", "%@ hours", "%@ 小时"),
            ("accessibility.freshness.age.day %@", "%@ day", "%@ 天"),
            ("accessibility.freshness.age.days %@", "%@ days", "%@ 天")
        ]

        for (key, englishValue, chineseValue) in expectations {
            XCTAssertEqual(
                english.localizedString(forKey: key, value: nil, table: nil),
                englishValue
            )
            XCTAssertEqual(
                simplifiedChinese.localizedString(forKey: key, value: nil, table: nil),
                chineseValue
            )
        }

        let englishRemaining = english.localizedString(
            forKey: "accessibility.remainingPercent %@",
            value: nil,
            table: nil
        )
        let chineseRemaining = simplifiedChinese.localizedString(
            forKey: "accessibility.remainingPercent %@",
            value: nil,
            table: nil
        )

        XCTAssertEqual(String(format: englishRemaining, "18%"), "18% remaining")
        XCTAssertEqual(String(format: chineseRemaining, "18%"), "剩余 18%")
    }

    func testThemePreferencesMapToAppKitAppearances() {
        XCTAssertNil(ThemePreference.system.appAppearanceName)
        XCTAssertEqual(ThemePreference.terminalDark.appAppearanceName, .darkAqua)
        XCTAssertEqual(ThemePreference.terminalLight.appAppearanceName, .aqua)
    }

    @MainActor
    func testSystemThemeClearsLightAppearanceFromExistingSurfaces() {
        let application = NSApplication.shared
        let originalApplicationAppearance = application.appearance
        defer { application.appearance = originalApplicationAppearance }

        let statusView = NSView(frame: .zero)
        let popoverView = NSView(frame: .zero)
        let dashboardWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )

        AppAppearance.apply(
            .terminalLight,
            application: application,
            statusView: statusView,
            popoverView: popoverView,
            dashboardWindow: dashboardWindow
        )
        XCTAssertEqual(application.appearance?.name, .aqua)
        XCTAssertEqual(statusView.appearance?.name, .aqua)
        XCTAssertEqual(popoverView.appearance?.name, .aqua)
        XCTAssertEqual(dashboardWindow.appearance?.name, .aqua)

        AppAppearance.apply(
            .system,
            application: application,
            statusView: statusView,
            popoverView: popoverView,
            dashboardWindow: dashboardWindow
        )
        XCTAssertNil(application.appearance)
        XCTAssertNil(statusView.appearance)
        XCTAssertNil(popoverView.appearance)
        XCTAssertNil(dashboardWindow.appearance)
    }

    private func resetUTCDate(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        hour: Int = 0,
        minute: Int = 0,
        second: Int = 0
    ) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        return try XCTUnwrap(calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute, second: second
        )))
    }

    private func localizationBundle(_ language: String) throws -> Bundle {
        let url = try XCTUnwrap(Bundle.main.url(forResource: language, withExtension: "lproj"))
        return try XCTUnwrap(Bundle(url: url))
    }

    private func parse(_ result: [String: Any]) throws -> QuotaSnapshot {
        try RateLimitsParser.parse(
            limitsResult: result,
            accountResult: nil,
            executable: codex,
            fetchedAt: Date(timeIntervalSince1970: 1_900_000_000)
        )
    }

    private func snapshot(
        defaultLimitID: String,
        buckets: [QuotaBucketSnapshot]
    ) -> QuotaSnapshot {
        QuotaSnapshot(
            buckets: buckets,
            defaultLimitID: defaultLimitID,
            fetchedAt: Date(),
            account: nil,
            codex: codex
        )
    }

    private func bucket(
        _ id: String,
        name: String? = nil,
        plan: String? = "pro",
        windows: [QuotaWindowSnapshot]
    ) -> QuotaBucketSnapshot {
        QuotaBucketSnapshot(
            limitID: id,
            limitName: name,
            planType: plan,
            windows: windows
        )
    }

    private func window(
        _ kind: QuotaWindowKind,
        used: Int,
        windowMinutes: Int? = nil
    ) -> QuotaWindowSnapshot {
        QuotaWindowSnapshot(
            kind: kind,
            usedPercent: used,
            windowMinutes: windowMinutes ?? (kind == .fiveHour ? 300 : 10_080),
            resetsAt: nil
        )
    }
}
