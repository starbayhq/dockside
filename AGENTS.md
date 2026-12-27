# Working on Dockside

## Commit messages

Write every commit as `type(scope): summary`.

- **Type:** `feat`, `fix`, `docs`, `test`, `perf`, `refactor` or `chore`, for the main purpose of the change.
- **Scope:** the subject the change is about, in lowercase and usually one word. Common ones here are `dock`, `icons`, `workspaces`, `folders`, `previews`, `menus`, `settings`, `launcher`, `agents` and `install`. Reuse one before adding another. Don't use file names or issue numbers.
- Leave the scope out only when the change covers the whole repo or no single subject fits.
- **Summary:** start with a lowercase imperative verb, such as `add`, `record` or `remove`. Be specific and concise. Keep the case of names and acronyms, and don't end with a period.
- When the reason isn't obvious, explain it in a body after a blank line.

Examples:

- `perf(icons): reuse artwork while a workspace folds`
- `fix(settings): detect edits after a fresh install`
- `test(folders): check Quick Look placement on a side dock`
- `docs(install): explain how to install Dockside with Deck`
