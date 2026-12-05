import Foundation
import Testing
@testable import Option1Core

@Suite("AccessibilitySyncPolicyTests")
struct AccessibilitySyncPolicyTests {
    @Test("Already trusted click syncs state immediately without prompting or polling")
    func alreadyTrustedClickSkipsPromptAndClearsWindow() {
        var policy = AccessibilitySyncPolicy(isTrusted: false, isMainWindowVisible: false)
        let t0 = Date(timeIntervalSince1970: 1_000)

        let first = policy.decideRequestAction(currentTrusted: false, now: t0)
        #expect(first == .promptAndOpenSettings)
        #expect(policy.shouldPoll(now: t0.addingTimeInterval(10)) == true)

        let second = policy.decideRequestAction(currentTrusted: true, now: t0.addingTimeInterval(15))
        #expect(second == .alreadyTrusted)
        #expect(policy.isTrusted == true)
        #expect(policy.observationWindowDeadline == nil)
        #expect(policy.shouldPoll(now: t0.addingTimeInterval(15)) == false)
    }

    @Test("First untrusted click prompts once, subsequent clicks open settings only")
    func firstPromptThenOpenSettingsOnly() {
        var policy = AccessibilitySyncPolicy(isTrusted: false, isMainWindowVisible: true)
        let t0 = Date(timeIntervalSince1970: 2_000)

        #expect(policy.decideRequestAction(currentTrusted: false, now: t0) == .promptAndOpenSettings)
        #expect(policy.hasPromptedInSession == true)

        #expect(policy.decideRequestAction(currentTrusted: false, now: t0.addingTimeInterval(5)) == .openSettingsOnly)
        #expect(policy.decideRequestAction(currentTrusted: false, now: t0.addingTimeInterval(10)) == .openSettingsOnly)
    }

    @Test("Polling runs only when untrusted and either window visible or within observation window")
    func pollingLifecycleRespectsTrustVisibilityAndDeadline() {
        var policy = AccessibilitySyncPolicy(isTrusted: false, isMainWindowVisible: false, observationDuration: 60)
        let t0 = Date(timeIntervalSince1970: 3_000)

        // Untrusted, hidden, no observation window -> no polling
        #expect(policy.shouldPoll(now: t0) == false)

        // Main window visible -> polls
        policy.setMainWindowVisible(true)
        #expect(policy.shouldPoll(now: t0) == true)

        // Becoming trusted stops polling immediately even while window is visible
        #expect(policy.applyTrustUpdate(true) == true)
        #expect(policy.shouldPoll(now: t0) == false)

        // Revoking trust while window hidden does not poll without an observation window
        policy.setMainWindowVisible(false)
        #expect(policy.applyTrustUpdate(false) == true)
        #expect(policy.shouldPoll(now: t0) == false)

        // Clicking prompt opens a 60s observation window even when window is hidden
        _ = policy.decideRequestAction(currentTrusted: false, now: t0)
        #expect(policy.shouldPoll(now: t0.addingTimeInterval(59.9)) == true)
        #expect(policy.shouldPoll(now: t0.addingTimeInterval(60.0)) == false)
    }

    @Test("Becoming trusted clears observation window so later revoke while hidden does not poll")
    func becomingTrustedClearsObservationWindow() {
        var policy = AccessibilitySyncPolicy(isTrusted: false, isMainWindowVisible: false, observationDuration: 60)
        let t0 = Date(timeIntervalSince1970: 4_000)

        _ = policy.decideRequestAction(currentTrusted: false, now: t0)
        #expect(policy.shouldPoll(now: t0.addingTimeInterval(5)) == true)

        #expect(policy.applyTrustUpdate(true) == true)
        #expect(policy.observationWindowDeadline == nil)

        // Revoked again within original 60s window while hidden -> stays idle
        #expect(policy.applyTrustUpdate(false) == true)
        #expect(policy.shouldPoll(now: t0.addingTimeInterval(10)) == false)
    }
}
