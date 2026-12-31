# Demo: The Agency in about 20 minutes

Run everything in **Command Prompt**, from the `the-agency-windows` folder. You tell a captain what to build, two agents build it side by side, and you open the finished app.

Times are from one test run. Yours will differ. The live part uses your Claude quota: one captain, two builder agents and their reviewers.

## The day before

1. Do the whole demo once. Keep that finished `agency-demo` folder as your backup.
2. Check that you have enough Claude quota for a second run.

## 10 minutes before

```bat
demo\demo.cmd --prepare
```

This checks your PC and creates an empty demo project (about 30 seconds). Close other windows and make the Command Prompt text bigger (Ctrl + mouse wheel).

## The demo

```bat
demo\demo.cmd
```

Press Enter for each step.

| Step | Time | What to say |
|------|------|-------------|
| Start | 1 min | "I talk to one agent, the captain. It splits the work and gives each part to its own agent." |
| 1. Project | 1 min | "One command gives any project the team, the skills and the safety rules." |
| 2. Safety rules | 1 min | "Claude cannot force-push or merge by accident. The rule stops the command before it runs." |
| 3. Receipt | 2 min | "After a review, the code gets a receipt. Change one line afterwards, and the pull request is refused." |
| 4. Captain | 3 min | "I only describe what I want. The captain decides which agents are needed, and it does not write the code itself." |

### When the captain window opens

1. If Claude asks whether you trust the folder, choose **Yes**.
2. If it asks to run a command from `agency/tools`, choose **Yes, and don't ask again**.
3. After about 3 minutes it shows two agents, usually `web` and `cli`, and asks to start them. Type:

   ```text
   Yes, start both.
   ```

4. Two windows open, one per agent. Trust the folder in each. Put them side by side.

### While they build (about 8 minutes)

Stay in the captain window. If an agent has a question, it asks the captain, and the captain asks you. Only Claude Code's own permission prompts appear in the agent windows. Talk about:

- **Separate copies:** each agent works in its own copy of the project, so they cannot overwrite each other.
- **Reviews:** when an agent finishes, reviewer agents check its work before it is committed. Point at them when they appear.
- **Messages:** the agents send messages to the captain through a small local database.

If a red **BLOCKED ... ATTACK KITTENS** message appears, that is good for the demo: "That is a safety rule. Claude tried a command we do not allow, and now it uses the right tool."

### Show the result (about 2 minutes)

When both agents are done, type this in the **captain** window:

```text
Both agents say they are done. Read their messages, bring both parts together on main, and tell me how to try them.
```

Then open the web page and run the command line tool from the demo project folder. The captain tells you the exact names; in the test run they were:

```bat
apps\web\index.html
node apps/cli/split.js 100 10 3
```

Both should show the same answer. 110.00 does not divide evenly by 3, so look at how they handle the last cent.

## If something goes wrong

| Problem | What to do |
|---------|------------|
| Claude is slow, or the quota runs out | Open the finished folder from the day before and show that result. |
| No internet or no quota at all | `demo\demo.cmd --no-captain` shows steps 1 to 3 without Claude. |
| The captain does not ask to start the agents | Type: `Start both agents now.` |
| An agent window did not open | In a new Command Prompt, in the demo project: `agency\tools\agent-launch web cli` |
| An agent stops and waits | Look in the captain window for a question, then in the agent's window for a permission prompt. |

## Questions people ask

- **Does the captain write code?** No. It plans, creates agents and brings their work together.
- **Does the receipt prove a review happened?** No. It proves the code has not changed since the receipt was signed. In step 3 we sign an example without a review.
- **Are commits blocked without a review?** No, only pull requests. Commits show a note.
- **What does it cost?** Every running agent uses your Claude quota. That is why the captain asks before starting them.
- **Mac or Linux?** This copy is made for Windows. The Windows changes are not tested on Mac or Linux.

## Afterwards

Close the agent windows and delete the `agency-demo` folder next to `the-agency-windows` when you no longer need it. Each run makes a new folder (`agency-demo-2`, and so on).
