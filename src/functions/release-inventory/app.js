import { appendEvent } from "../../shared/event-store.js";
import { simulatedDelay } from "../../shared/delay.js";

export const handler = async (event) => {
  const { orderId, inventoryReservationId } = event;

  console.info("release-inventory: invocada", { orderId, inventoryReservationId });

  await simulatedDelay();

  if (!orderId) {
    throw new Error("orderId is required");
  }

  console.debug("release-inventory: appending INVENTORY_RELEASED", { orderId });

  await appendEvent({
    orderId,
    version: 11,
    eventType: "INVENTORY_RELEASED",
    eventData: { inventoryReservationId: inventoryReservationId ?? null },
  });

  console.info("release-inventory: INVENTORY_RELEASED registrado", { orderId });

  return { ...event };
};
