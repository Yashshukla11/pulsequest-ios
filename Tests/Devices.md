# Device acceptance checklist

Use two test profiles and a disposable backend. These checks require Xcode, an iPhone and a paired Apple Watch. They have not yet been run on hardware.

- [ ] Build Debug for iPhone and watchOS, then archive the iPhone target. Verify both HealthKit entitlements, the embedded Watch app, icons and signing identities.
- [ ] Decline Health access. Confirm that the dashboard leaves missing measurements blank and the workout timer remains usable. Grant selected permissions and verify today's readings against the same Apple Health data and time window. Switch the step source, relaunch and confirm that it persists.
- [ ] Start a standalone Watch workout, confirm live metrics when available, pause, resume and end. Confirm exactly one saved workout appears in Health. Start a guided workout from iPhone and check Watch launch, exercise names, remaining time, pause, resume and termination. Disconnect briefly and verify manual Watch stop.
- [ ] Try the three durations and shuffle. Confirm the 10-second preview, spoken countdown, 30-second work phase and automatic advance. Lock the phone and verify the session pauses. End early and check the journal counts only elapsed training time.
- [ ] Decline camera access and retry without recording. Then record a short session with review disabled. Check portrait orientation, playback, the pause gap, no microphone sound, no server requests and local deletion.
- [ ] Use a trusted HTTPS server and a consenting tester. Compare clear front views, a cropped view, an empty frame, a second person and an incomplete movement. Check avatar mirroring, live cues and post-session reports. Disable networking during an interval and check the visible interruption.
- [ ] Confirm unwitnessed sessions do not rank. Test a full witnessed routine, a second account, ties, time windows, city, district and gender filters. Check that steps and meals affect personal progress only.
- [ ] Sign out and verify separate journals. Log in again on the same phone, delete the test account and verify revocation and deletion. Check low storage and permission changes before a pilot.
