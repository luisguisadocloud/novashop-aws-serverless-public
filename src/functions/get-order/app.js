import { jsonResponse } from "../../shared/http.js";
import { getOrder } from "../../shared/orders-repository.js";

export const handler = async (event) => {
  console.info("get-order: invocada");

  try {
    const orderId = event.pathParameters?.orderId;

    if (!orderId) {
      console.info("get-order: orderId ausente en pathParameters");
      return jsonResponse(400, { message: "orderId es obligatorio." });
    }

    console.debug("get-order: consultando read model", { orderId });

    const order = await getOrder(orderId);

    if (!order) {
      console.info("get-order: orden no encontrada", { orderId });
      return jsonResponse(404, { message: "Orden no encontrada." });
    }

    console.info("get-order: orden encontrada", { orderId, status: order.status });

    return jsonResponse(200, order);
  } catch (error) {
    console.error("get-order: error no controlado", {
      message: error.message,
      stack: error.stack,
    });

    return jsonResponse(500, {
      message: "No se pudo consultar la orden.",
      error: error.message,
    });
  }
};
