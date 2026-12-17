# Engineering readiness (IB-01–24)
Draft rollout. All results must identify the commit. See feature_list.json.

## Implementation and acceptance
| IDs | Implementation | Remaining acceptance |
|---|---|---|
| IB-01, 10, 13 | Reusable PR/deploy quality lane, exact Flutter 3.50.2 and Node pins, lockfile, analyzer gate, audit | Full formatter enforcement and branch ruleset owner setup; SDK material import migration explicitly baselined |
| IB-02, 03, 07 | Typed draft states, explicit review, strict date, content-addressed owner-scoped writes | Verify UI and emulator; identical reviewed measurement/date is treated as same report. Legacy incomplete reports retained in cloud but excluded from new report queries/chart |
| IB-04 | Field-level report/checkpoint rules and emulator regressions | Roll out rules together with app, after owner approval. Existing documents remain readable/deletable |
| IB-05, 12 | Android synthetic native workflow, existing native vault tests and Firebase emulator | Physical iOS/Android, HealthKit authorization, device protection and OS backup evidence. Never enable verified flag on emulator evidence alone |
| IB-06, 11, 19 | Retire public MQTT service, generated artifact cleanup, AST privacy checks/codemod | Broader unused public API and full graph-cycle checks; existing Git history not rewritten |
| IB-08, 09 | Storage-neutral checkpoint interface, device-local journal, server reconciliation, uncertain save preserves copy | Full deletion protocol, manual orphan recovery, multi-process atomicity and deeper vault decomposition |
| IB-14–16 | Seeded parser/unit properties, interval-union oracle, cache differential and synthetic visual goldens | Review visual baselines, expand malformed XML/archive fuzz coverage |
| IB-17, 21 | Existing fault tests, seeded replay, bounded protocol models and journal reopening | Full model-to-implementation harness and deterministic crash/replay across native platforms |
| IB-18 | Three targeted executable mutants | Broader mutation score and equivalence review |
| IB-20 | Fixed-vocabulary local operation duration/outcome traces | No remote telemetry; further tracing and performance budgets pending |
| IB-22, 23 | Bounded TLA+ import/sync/restore/checkpoint save safety, real-valued SMT constraints | Not proofs of Dart floating-point code, actual SQLCipher, native OS, liveness or full recovery |
| IB-24 | AGENTS.md, feature list, progress and handoff | Owner review, CODEOWNERS/branch ruleset |

## Commands
flutter pub get --enforce-lockfile
dart run tool/check_architecture.dart
python3 tool/check_analyzer.py
flutter test --no-pub --coverage
python3 tool/mutation_smoke.py
dart run tool/codemod_report_parser.dart
python3 -m unittest discover -s .github/scripts -p 'test_*.py'
python3 .github/scripts/check_private_assets.py
npm ci --ignore-scripts
npx --no-install firebase emulators:exec --only auth,firestore --project demo-inbody-rules "node --test tool/test_firestore_rules.mjs"

Privacy guard and CI must use only synthetic data; no production services or real health data. Formatting and tooling audit are advisory during migration; Functions runtime audit, emulator contracts, Flutter tests/analysis, formal models and privacy guards are blocking. Set repository branch ruleset to require required-quality after reviewing the PR. Physical-device validation remains separate.

## Android toolchain compatibility
The pinned Flutter 3.50.2 / AGP 9.3.1 build uses an API 36 compile SDK floor for Android library subprojects via the public LibraryAndroidComponentsExtension.finalizeDsl callback. This bridges older locked plugins (notably file_picker 8.0.7 compiling with API 34 against flutter_plugin_android_lifecycle 2.0.33 requiring 36) without modifying cached packages, lowering a higher compile SDK, changing target/min SDK, or skipping AAR metadata validation. The callback is registered before subproject evaluation. The native workflow executes the existing real build and integration test, and checks that root and app Gradle settings and the lockfile stay unchanged. Remove the bridge after upgrading and verifying all plugins. Existing Kotlin compatibility warnings (including patrol 4.2.0) require a separately verified built-in Kotlin migration; they were not the cause of the reported AAR failure. Emulator success is not physical-device acceptance.
