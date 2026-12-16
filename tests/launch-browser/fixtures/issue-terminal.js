// Only the pass marker leaves this synthetic terminal. The parent waits
// until the offline provider starts before signalling cancellation.
let output = "";
let step = 0;
const decoder = new TextDecoder();
const terminal = new Bun.Terminal({
  data(term, bytes) {
    output += decoder.decode(bytes, { stream: true });
    if (step === 0 && output.includes("Choose the next step")) {
      step++;
      term.write("New change\ncalendar-reminders\nWhy\nMy unsaved reason\nDraft with AI\n\nyes\n");
    }
    if (step === 1 && output.includes("Request cancelled.")) {
      step++;
      output = output.slice(output.indexOf("Request cancelled."));
    }
    if (step === 2 && output.includes("Why · My unsaved reason") && output.includes("Edit a field")) {
      step++;
      process.stdout.write("preserved\n");
      term.write("\nyes\n\n");
    }
  },
});
const child = Bun.spawn([process.argv[2], "work", "plan", process.argv[3]], {
  terminal,
  env: { ...process.env, PATH: process.env.SETUP_PATH },
});
process.stdin.on("data", () => terminal.write("\n"));
process.stdin.on("end", () => child.kill());
const status = await child.exited;
terminal.close();
process.exit(step === 3 && status === 0 ? 0 : 1);
