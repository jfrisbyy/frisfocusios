<!-- finish-gaps:begin -->
## Finishing work
- "Finish it", "make it 100%", "build the vision": use the finish-gaps skill (vision mode).
- If GAPS.json exists and is approved, use the finish-gaps skill (/finish-gaps).
- Never hand-edit a gap to "passed"; run python3 .gaps/bin/gaps.py verify <id>.
- Never delete, skip, or weaken tests to make a gap pass.
- Never run `gaps.py approve` unless the human tells you to; it is their checkpoint.
- Build: `xcodebuild -scheme "$SCHEME" -destination "platform=iOS Simulator,id=$SIM_UDID" -quiet build`   Test one: `xcodebuild test -scheme "$SCHEME" -destination "platform=iOS Simulator,id=$SIM_UDID" -only-testing:Target/Class/testName -quiet`   Full tests: `xcodebuild test -scheme "$SCHEME" -destination "platform=iOS Simulator,id=$SIM_UDID" -quiet`
<!-- finish-gaps:end -->
