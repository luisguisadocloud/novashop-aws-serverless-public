import { randomUUID } from "node:crypto";
import { appendEvent } from "../../shared/event-store.js";
import { jsonResponse } from "../../shared/http.js";

export const handler = async (event) => {
  console.info("create-order: invocada");

  try {
    const body = JSON.parse(event.body ?? "{}");

    const {
      customerId,
      items,
      totalAmount,
      currency = "PEN",
      simulateInventoryFailure = false,
      simulatePaymentFailure = false,
      simulateFraudDetected = false,
      simulateCompleteOrderFailure = false,
    } = body;

    console.debug("create-order: body recibido", {
      customerId,
      itemCount: items?.length,
      totalAmount,
      currency,
      simulateInventoryFailure,
      simulatePaymentFailure,
      simulateFraudDetected,
      simulateCompleteOrderFailure,
    });

    if (!customerId) {
      console.info("create-order: validación fallida — customerId ausente");
      return jsonResponse(400, { message: "customerId es obligatorio." });
    }

    if (!Array.isArray(items) || items.length === 0) {
      console.info("create-order: validación fallida — items vacío o inválido");
      return jsonResponse(400, { message: "items debe tener al menos un elemento." });
    }

    if (typeof totalAmount !== "number" || totalAmount <= 0) {
      console.info("create-order: validación fallida — totalAmount inválido", { totalAmount });
      return jsonResponse(400, { message: "totalAmount debe ser un número mayor a 0." });
    }

    const orderId = randomUUID();
    console.info("create-order: appending ORDER_SUBMITTED", { orderId, customerId });

    await appendEvent({
      orderId,
      version: 1,
      eventType: "ORDER_SUBMITTED",
      eventData: {
        customerId,
        items,
        totalAmount,
        currency,
        simulateInventoryFailure,
        simulatePaymentFailure,
        simulateFraudDetected,
        simulateCompleteOrderFailure,
      },
    });

    console.info("create-order: ORDER_SUBMITTED registrado", { orderId });

    return jsonResponse(202, {
      message: "Orden recibida y enviada a procesamiento.",
      orderId,
      status: "ORDER_SUBMITTED",
    });
  } catch (error) {
    console.error("create-order: error no controlado", {
      message: error.message,
      stack: error.stack,
    });

    return jsonResponse(500, {
      message: "No se pudo registrar la orden.",
      error: error.message,
    });
  }
};
