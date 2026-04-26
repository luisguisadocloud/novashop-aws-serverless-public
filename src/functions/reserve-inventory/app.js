import { randomUUID } from "node:crypto";
import { appendEvent } from "../../shared/event-store.js";
import { simulatedDelay } from "../../shared/delay.js";

export const handler = async (event) => {
  const { orderId, simulateInventoryFailure = false } = event;

  console.info("reserve-inventory: invocada", { orderId });

  await simulatedDelay();

  if (!orderId) {
    throw new Error("orderId is required");
  }

  if (simulateInventoryFailure) {
    console.info("reserve-inventory: fallo simulado activado", { orderId });
    throw new Error("Inventory reservation failed by simulation");
  }

  const inventoryReservationId = `inv-${randomUUID()}`;

  console.debug("reserve-inventory: appending INVENTORY_RESERVED", {
    orderId,
    inventoryReservationId,
  });

  await appendEvent({
    orderId,
    version: 2,
    eventType: "INVENTORY_RESERVED",
    eventData: { inventoryReservationId },
  });

  console.info("reserve-inventory: INVENTORY_RESERVED registrado", {
    orderId,
    inventoryReservationId,
  });

  return {
    ...event,
    inventoryReservationId,
  };
};
