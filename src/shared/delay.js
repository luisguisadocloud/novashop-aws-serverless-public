export async function simulatedDelay() {
  const ms = parseInt(process.env.SIMULATED_DELAY_MS ?? "0", 10);
  if (ms > 0) await new Promise((resolve) => setTimeout(resolve, ms));
}
