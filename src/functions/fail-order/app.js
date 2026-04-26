import { appendEvent } from "../../shared/event-store.js";
import { simulatedDelay } from "../../shared/delay.js";

export const handler = async (event) => {
  const { orderId, customerId, totalAmount } = event;

  console.info("fail-order: invocada", { orderId });

  await simulatedDelay();

  if (!orderId) {
    throw new Error("orderId is required");
  }

  const failureReason =
    event?.error?.Cause ?? event?.error?.Error ?? "Unknown processing error";

  console.info("fail-order: registrando fallo", { orderId, failureReason });

  await appendEvent({
    orderId,
    version: 20,
    eventType: "ORDER_FAILED",
    eventData: { failureReason, customerId, totalAmount },
  });

  console.info("fail-order: ORDER_FAILED registrado", { orderId, failureReason });

  return {
    ...event,
    failureReason,
  };
};
