# Engineering readiness progress
- Branch created from fff97be; draft PR #53.
- 72987e7: report review and idempotency.
- 937d75d: schema and emulator cases; syntax fixed at 58bd6ed.
- b1da96d: quality and deployment gate.
- 43fdfed: journal and storage-neutral checkpoint interface.
- a19db81: AST privacy check, pinned SDK and retired MQTT service.
- 58bd6ed: Firebase rules fixed, SDK lockfile delta collected.
- 0b14278: bounded formal models, seeded properties, differential checks, mutation smoke and native synthetic lane.
- Run 49728351935: Functions and Firebase emulator passed; AST graph passed (85 modules, 353 imports, 31 roots); analyzer and lockfile mismatch blocked Flutter. Corrected exact CI-resolved lockfile and missing override annotations in follow-up. Final-head evidence pending.

- 35ba517: exact resolved lockfile, scoped SDK migration baseline, visual golden harness, local tracing and agent governance.
- Run 49728765072: Firebase emulator, Functions, formal passed; lockfile passed; analyzer caught one new initializing-formal lint (fixed f7b6b8b). Dependency checks 49728764971 passed. TLC 6253 generated / 1296 distinct states; SMT two UNSAT results.
- Seeded service-level model tests use synthetic import/sync sequences and failure/retry against in-memory repositories; not a native crash proof.

- Run 49729285573 / flutter job 153191263528 at 8792b61: 279 passed, five failed, two skipped. OCR review controllers were disposed before the dialog reverse transition ended; checkpoint UI test asserted superseded error wording. Fix awaits DialogRoute.completed, extends invalid/cancel/reopen regression, asserts preserved copy on uncertainty, and commits three reviewed synthetic layout golden baselines (Flutter test font). Removed temporary golden bootstrap; full quality rerun required.

- Run 49734879457 at 7573f63: 284 Flutter tests passed, two skipped, including checked-in goldens; Flutter failed at first targeted mutation. Zero weight in a full draft was already rejected by the muscle <= weight invariant, masking the zero-boundary mutant. Added independent direct refinement and named mass/overflow tests; mutation runner selects each target and requires real assertion failure. Firebase, Functions and formal jobs passed; aggregate failed as designed.
- Native run 49734879484: Android emulator booted but Gradle failed during app configuration with ApplicationExtension.getDefaultConfig linkage error. Repository AGP 8.11.1/Gradle 8.14/Kotlin 2.2.20 did not match Flutter 3.50.2's AGP 9-era plugin. Adopted exact pinned SDK template AGP 9.3.1/Gradle 9.5.0/Kotlin 2.4.20, documented compatibility flags, Java 21 and Android SDK 36/NDK 28.2.13676358. Native execution still requires CI evidence; physical-device flag remains disabled.

- 6295432: engineering quality run 49736294395 completed successfully (Flutter, Firebase, Functions, formal and aggregate gate). Native run 49736294294 failed before emulator initialization: standalone sdkmanager was not on PATH. The pinned ReactiveCircus action already installs command-line tools, accepts licenses and supports independent SDK platform, system-image and NDK inputs. Move SDK installation into that action (platform 36, emulator image 35, NDK 28.2.13676358); assert installed platform/NDK before executing unchanged integration test. Native acceptance still unverified.

- f7cbfe0: engineering quality run 49737004364 passed every job. Native run 49737004359 / job 153216393789 successfully installed SDK 36, NDK 28.2.13676358 and booted the API 35 emulator, then failed compiling app/build.gradle.kts: deprecated BaseAppModuleExtension accessor and Kotlin kotlinOptions/jvmTarget string are errors with the pinned AGP/Kotlin versions. Replace the Android accessor with explicit ApplicationExtension configuration (same public type used by Flutter 3.50.2's FlutterPluginUtils), and use Kotlin compilerOptions with JvmTarget.JVM_17 (pinned Flutter template). Keep Java 17 target, SDK/NDK, app ID, Firebase plugin, legacy-plugin compatibility flags and native test unchanged. Native build/test verification pending on follow-up head.

- dd9a1a4: engineering quality run 49738248368 passed all jobs. Native job 153220463633 failed before Gradle execution with package identifier/launch activity not found. Flutter 3.50.2 AndroidProject.namespace requires literal `android { ... namespace ... }`; previous extensions.configure block hid the namespace from the tool. Preserve public ApplicationExtension through a script-local android function while restoring the recognizable DSL block. Use explicit release build-type lookup. Added package-discovery/launcher/backup-policy regression checks to native preflight and existing Python discovery suite. No manifest package attribute, identity change or warning suppression. Full native execution pending.
