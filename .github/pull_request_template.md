<!-- Title: a plain sentence saying what this does, such as "Show when a request fails". See CONTRIBUTING's guide. -->

## Summary

<!-- One or two sentences: what this changes, and why. -->

## Changes

<!-- One short bullet for each change a reviewer should know about. -->

-

## Testing

<!-- What you ran, and on which macOS, Xcode and simulator runtime. For a change to a view, also scripts/view-snapshots.sh; for a change to the probe, scripts/model-integration.sh. -->

- [ ] `scripts/format.sh --check` passes
- [ ] `xcodebuild test -project BrimApp.xcodeproj -scheme CI_macOS -destination 'platform=macOS'` passes with no warnings

## Related issues

<!-- "Closes #12" for an issue this fixes, or "None". -->
