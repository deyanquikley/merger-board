1. Before writing any code, describe your approach and wait for approval.
2. If the requirements I give you are ambiguous, ask clarifying questions before writing any code.
3. After you finish writing any code, list the edge cases and suggest test cases to cover them.
4. If a task requires changes to more than 3 files, stop and break it into smaller tasks first.
5. When there’s a bug, start by writing a test that reproduces it, then fix it until the test passes.
6. Every time I correct you, reflect on what you did wrong and come up with a plan to never make the same mistake again.
7. Do not build monolithic files. Spread out functionality in “one function, one file” , otherwise you will end up with a single 20K lines file that becomes harder and harder for Claude to debug.
8. Don’t use tools such as sed and awk for making code changes , use your editor (otherwise sed might edit/replace multiple occurrences of the search/replace term, even in places you did not meant to touch)
9. Git commit after every change (so you can easily revert changes to an earlier version)
10. Keep a changelog file with comprehensive description of changes, git commit ids and timestamps
11. Ask for approval before deleting any files