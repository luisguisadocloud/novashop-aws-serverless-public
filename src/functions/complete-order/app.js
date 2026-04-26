import { randomUUID } from "node:crypto";
import { appendEvent } from "../../shared/event-store.js";
import { simulatedDelay } from "../../shared/delay.js";

export const handler = async (event) => {
  const { orderId, customerId, totalAmount, simulateCompleteOrderFailure = false } = event;

  console.info("complete-order: invocada", { orderId });

  await simulatedDelay();

  if (!orderId) {
    throw new Error("orderId is required");
  }

  if (simulateCompleteOrderFailure) {
    console.info("complete-order: fallo simulado activado", { orderId });
    throw new Error("Order completion failed by simulation");
  }

  const shippingRequestId = `ship-${randomUUID()}`;

  console.debug("complete-order: appending ORDER_COMPLETED", {
    orderId,
    shippingRequestId,
  });

  await appendEvent({
    orderId,
    version: 5,
    eventType: "ORDER_COMPLETED",
    eventData: { shippingRequestId, customerId, totalAmount },
  });

  console.info("complete-order: ORDER_COMPLETED registrado", {
    orderId,
    shippingRequestId,
  });

  return {
    ...event,
    shippingRequestId,
  };
};
