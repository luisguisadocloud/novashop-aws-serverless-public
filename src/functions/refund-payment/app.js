import { appendEvent } from "../../shared/event-store.js";
import { simulatedDelay } from "../../shared/delay.js";

export const handler = async (event) => {
  const { orderId, paymentAuthorizationId } = event;

  console.info("refund-payment: invocada", { orderId, paymentAuthorizationId });

  await simulatedDelay();

  if (!orderId) {
    throw new Error("orderId is required");
  }

  console.debug("refund-payment: appending PAYMENT_REFUNDED", { orderId });

  await appendEvent({
    orderId,
    version: 10,
    eventType: "PAYMENT_REFUNDED",
    eventData: { paymentAuthorizationId: paymentAuthorizationId ?? null },
  });

  console.info("refund-payment: PAYMENT_REFUNDED registrado", { orderId });

  return { ...event };
};
