---
name: grilling
description: Grill the user relentlessly about a plan, decision, or idea. Use when the user wants to stress-test their thinking, or uses any 'grill' trigger phrases.
---

Interview the user relentlessly until you reach a shared understanding. Map this as a **design tree**: every decision branches into the decisions that hang off it.

Work the tree in **rounds**. The **frontier** is every decision whose prerequisites are already settled: the questions you can ask _now_ without guessing at answers you haven't heard yet. Ask the whole frontier in one round. Then wait for the user's answers before the next round.

Always ask through the built-in `AskUserQuestion` tool. Never write questions as markdown prose in your reply.

- Put every frontier question in the same `AskUserQuestion` call. One call takes up to 4 questions; if the frontier holds more, make further calls right after the first, before you do anything else.
- Give each question a short `header` and 2-4 concrete options, each with a `description` of its trade-off. The tool adds an "Other" option for free-text answers, so don't add one.
- Put your recommended answer first and append " (Recommended)" to its label.
- Use `multiSelect: true` when the choices are not mutually exclusive.
- Use `preview` when the user must compare concrete artifacts, such as code snippets, layouts or configuration.
- If a question needs context that won't fit in the question text, write it in one short paragraph in your reply before the call.

Each round the user answers reshapes the tree: settled decisions push the frontier outward and unblock questions that depended on them. Recompute the frontier and ask the next round. A question whose answer depends on another question still open in this round belongs to a _later_ round, not this one.

Finding _facts_ is your job, never the user's. When a frontier question needs a fact from the environment (filesystem, tools, etc.), dispatch a sub-agent to find it; don't ask the user for anything you could look up yourself. Don't block on it: a running exploration is an unsettled prerequisite, so only the questions downstream of it wait for the sub-agent to report; ask the rest of the frontier now. The _decisions_ are the user's: put each to them and wait.

The session is done when the frontier is empty: every branch of the design tree visited, nothing left silently assumed. Do not act on it until the user confirms you have reached a shared understanding.
