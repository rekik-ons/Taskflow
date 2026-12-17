# Taskly

A local-first Flutter productivity workspace for Chrome. This cumulative source release combines phases 9, 10 and 11 on top of phase 8. The release targets GitHub for source and Vercel for the web app. No site or account has been created.

## Start with PowerShell

Extract the archive, then open the taskly_project folder containing pubspec.yaml. The intended local toolchain is Flutter 3.47.6 and Dart 3.13.5.

~~~powershell
flutter pub get
flutter test
flutter run -d chrome
~~~

The web runner uses localhost port 7357. Browser storage is specific to origin and browser profile. A different port, a preview URL, a production domain or a fresh Chrome profile can each show a different workspace. Export a backup before switching.

## Using Taskly

- Start on Home. Choose Personalize or use the profile button. Your space has a display name, five color palettes, light, dark and system modes, reduced motion, completion celebrations and dashboard section controls. The display name is local.
- At 900 logical pixels and above, a sidebar links all eight main screens. Smaller windows use a scrolling navigation bar. Use New task or + to create a task.
- Tasks supports search across titles, descriptions, notes, filenames and steps. Combine category, due range, priority and status. Choose Manual under Sort to drag rows. In other sorts swipe right to complete or reopen, left to delete with undo. The checkbox button works with a keyboard.
- The editor supports start dates, due dates, time, duration, subtasks, notes and up to three files of 1 MiB each. Calendar shows start and due milestones. A completed recurring task creates the next occurrence.
- Assistant uses local English rules. Try “Study five chapters for my exam next Friday”. Confirm the date, review the steps and approve before creation. A daily plan fits available minutes and uses 30 minutes for missing estimates. No LLM or API key is used.
- Focus has configurable Pomodoro intervals and saves completed sessions. Rewards grants 10 XP per completed task with a timestamp and one level per 100 XP. Insights uses recorded completions. Access the bell on Home for optional reminders. Browser notifications require permission and an open tab. A background tab may be delayed.

## Data ownership and privacy

Your space → Export backup downloads the saved tasks, attachments, categories, settings, local profile, weekly goal and focus sessions. Save changes before exporting. Backups are unencrypted JSON. Never commit them or place them in the web folder. The repository includes ignore rules for unrenamed Taskly backup files.

To move devices, export from the original browser and restore on the new one. Close other Taskly tabs first. Restore validates the format and requests confirmation before replacing data. It attempts rollback on a write failure. Keep a separate backup in case of interruption. System notifications must be enabled again after import. Erase local data requires confirmation and restores default categories. It does not delete previously downloaded files or change site permissions.

There is no authentication, server database, telemetry service or automatic synchronization. Local storage can be evicted by the browser. The release build generates an offline asset cache after the first successful online visit. Wait for installation before testing offline and close old tabs to switch cached releases. Development mode is separate from this release cache.

## GitHub and Vercel preparation

The project root contains pubspec.yaml, web, vercel.json, tool and the hidden .github folder. Keep these together at repository root, including .github/workflows/web.yml. If nesting the project, GitHub workflows still belong at repository root and their working directory must be adjusted. The Android source from phase 8 is retained for continuity and is outside the web release pipeline.

- GitHub Actions runs analysis, Flutter tests, simulated notification and cache checks, then builds an artifact named taskly-web. It does not publish the artifact. Inspect warnings and the first run before sharing the site.
- Vercel configuration selects a static output directory of build/web. The Linux build script uses an existing Flutter SDK or fetches Flutter stable into a temporary directory. A FLUTTER_REF environment variable can select a specific published tag. No token, Firebase project or paid API is required by the app.
- The build host needs network access for the Flutter SDK, engine and dependencies. Clock limits or missing tools may prevent a remote build. GitHub Actions also produces a static artifact after successful checks. Pin a tested Flutter tag and commit the generated pubspec.lock for reproducibility after the first successful build.
- No GitHub push, Vercel link, automatic production release or store submission was performed. Connecting the repository to a hosting service is a separate action.

## Dependencies

Flutter and Dart, flutter_riverpod, hive_flutter, file_picker, flutter_local_notifications and timezone. Tests use flutter_test. Exact dependency constraints are in pubspec.yaml. The web theme uses Flutter typography to avoid runtime Google Fonts requests. Build helpers use Bash, Git and Node.js on the automated Linux build host.

## Verification checklist

The included browser and offline tests use simulated APIs and fixture data. Flutter compilation, real Chrome behavior and Vercel builds were not verified in the authoring environment.

1. Run the three local commands above. Review tests and any analyzer output in GitHub.
2. Check first launch, name, palette, dashboard, reduced motion, narrow screen and desktop navigation.
3. Create a dated task with an attachment. Try editing, swipe, manual order, calendar, recurrence and notification permissions.
4. Cancel an Assistant draft and verify no save. Approve another draft, complete it and compare XP and Insights. Start and pause Focus.
5. Export test data, restore in a separate browser profile and check the attachment, goal and focus history. Check malformed backups are rejected. Test erase only in the disposable profile.
6. Verify the built site over HTTPS, wait for the worker to install, reload offline and test a subsequent release update.
