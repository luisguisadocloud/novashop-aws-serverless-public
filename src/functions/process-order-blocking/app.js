import { randomUUID } from "node:crypto";
import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, PutCommand } from "@aws-sdk/lib-dynamodb";
import { simulatedDelay } from "../../shared/delay.js";
import { jsonResponse } from "../../shared/http.js";

const ddb = DynamoDBDocumentClient.from(new DynamoDBClient());
const TABLE = process.env.BLOCKING_ORDERS_TABLE;

export const handler = async (event) => {
  console.info("process-order-blocking: invocada");

  try {
    const body = JSON.parse(event.body ?? "{}");
    const { customerId, items, totalAmount, currency = "PEN" } = body;

    console.debug("process-order-blocking: body recibido", {
      customerId,
      itemCount: items?.length,
      totalAmount,
      currency,
    });

    if (!customerId) {
      return jsonResponse(400, { message: "customerId es obligatorio." });
    }

    if (!Array.isArray(items) || items.length === 0) {
      return jsonResponse(400, { message: "items debe tener al menos un elemento." });
    }

    if (typeof totalAmount !== "number" || totalAmount <= 0) {
      return jsonResponse(400, { message: "totalAmount debe ser un número mayor a 0." });
    }

    const orderId = randomUUID();
    console.info("process-order-blocking: orden iniciada", { orderId });

    console.info("process-order-blocking: reservando inventario", { orderId });
    await simulatedDelay();

    console.info("process-order-blocking: autorizando pago", { orderId });
    await simulatedDelay();

    console.info("process-order-blocking: completando orden", { orderId });
    await simulatedDelay();

    await ddb.send(
      new PutCommand({
        TableName: TABLE,
        Item: {
          orderId,
          status: "COMPLETED",
          customerId,
          items,
          totalAmount,
          currency,
          createdAt: new Date().toISOString(),
        },
      })
    );

    console.info("process-order-blocking: orden completada", { orderId });

    return jsonResponse(200, {
      message: "Orden procesada.",
      orderId,
      status: "COMPLETED",
    });
  } catch (error) {
    console.error("process-order-blocking: error no controlado", {
      message: error.message,
      stack: error.stack,
    });

    return jsonResponse(500, {
      message: "No se pudo procesar la orden.",
      error: error.message,
    });
  }
};
