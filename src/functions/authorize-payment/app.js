import { randomUUID } from "node:crypto";
import { appendEvent } from "../../shared/event-store.js";
import { simulatedDelay } from "../../shared/delay.js";

export const handler = async (event) => {
  const { orderId, simulatePaymentFailure = false } = event;

  console.info("authorize-payment: invocada", { orderId });

  await simulatedDelay();

  if (!orderId) {
    throw new Error("orderId is required");
  }

  if (simulatePaymentFailure) {
    console.info("authorize-payment: fallo simulado activado", { orderId });
    throw new Error("Payment authorization failed by simulation");
  }

  const paymentAuthorizationId = `pay-${randomUUID()}`;

  console.debug("authorize-payment: appending PAYMENT_AUTHORIZED", {
    orderId,
    paymentAuthorizationId,
  });

  await appendEvent({
    orderId,
    version: 4,
    eventType: "PAYMENT_AUTHORIZED",
    eventData: { paymentAuthorizationId },
  });

  console.info("authorize-payment: PAYMENT_AUTHORIZED registrado", {
    orderId,
    paymentAuthorizationId,
  });

  return {
    ...event,
    paymentAuthorizationId,
  };
};
