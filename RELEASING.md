# Releasing Eva Fashion Studio

Akash's rule (2026-12-11): the project lives in git and on GitHub.

- **Commit after every major change**: a fix round, a new feature, new art merged into the app, or a tooling change.
- **For every version** (`app/pubspec.yaml` `version:`):
  1. Bump the version, run `flutter analyze` and `flutter test`, and build `releases/EvaGames-<v>-arm64.apk`. Sign it with the same key, which stays in `C:/dev/keystores` and never goes in git.
  2. Write `releases/EvaGames-<v>-notes.md` and add a row to the decisions log in `docs/PLAN.md`.
  3. Commit, then run `git tag v<v>` and `git push --follow-tags`.
  4. Run `gh release create v<v> releases/EvaGames-<v>-arm64.apk --title "Eva Fashion Studio <v>" --notes-file releases/EvaGames-<v>-notes.md`.
- **APKs go to GitHub Releases only.** `releases/*.apk` is git-ignored.
- **Not in git:**
  - raw generation output (`art-src/gen`), full-canvas cuts (`art-src/items`), review sheets, `_removed_*` backups and voice renders: about 2 GB, all rebuildable from the job files and picks;
  - build output, model weights and logs;
  - keys: `*.jks`, `key.properties`, `.env`.
- Before every push, scan the staged files for keys, tokens and personal data.
