import { appendEvent } from "../../shared/event-store.js";
import { simulatedDelay } from "../../shared/delay.js";

export const handler = async (event) => {
  const { orderId, simulateFraudDetected = false } = event;

  console.info("fraud-check: invocada", { orderId });

  await simulatedDelay();

  if (!orderId) {
    throw new Error("orderId is required");
  }

  if (simulateFraudDetected) {
    console.info("fraud-check: fraude simulado detectado", { orderId });
    throw new Error("Fraud detected by simulation — order blocked");
  }

  console.debug("fraud-check: appending FRAUD_CHECK_PASSED", { orderId });

  await appendEvent({
    orderId,
    version: 3,
    eventType: "FRAUD_CHECK_PASSED",
    eventData: {},
  });

  console.info("fraud-check: FRAUD_CHECK_PASSED registrado", { orderId });

  return { ...event };
};
