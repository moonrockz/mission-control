// The CLI enables cancellation only when all three streams use a terminal.
// Keep the transcript in memory and exit on cancellation or provider failure.
let text = "";
let stage = 0;
const terminal = new Bun.Terminal({
  data(term, bytes) {
    text += new TextDecoder().decode(bytes);
    if (stage === 0 && text.includes("Setup checklist")) {
      stage++;
      term.write("9\n");
    }
    if (stage === 1 && text.includes("Suggest answers")) {
      stage++;
      term.write("1\n");
    }
    if (stage === 2 && text.includes("Press Enter to cancel")) {
      stage++;
      process.stdout.write("waiting\n");
    }
    if (stage === 3 && text.includes("Request cancelled.")) {
      stage++;
      process.stdout.write("cancelled\n");
      term.write("\x04");
    }
  },
});
const child = Bun.spawn([process.argv[2], "setup"], { terminal, env: { ...process.env, PATH: process.env.SETUP_PATH } });
process.stdin.on("data", () => terminal.write("\n"));
process.stdin.on("end", () => child.kill());
const status = await child.exited;
terminal.close();
process.exit(stage === 4 && status === 0 ? 0 : 1);
