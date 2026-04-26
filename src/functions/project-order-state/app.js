import { unmarshall } from "@aws-sdk/util-dynamodb";
import { PutCommand, UpdateCommand } from "@aws-sdk/lib-dynamodb";
import { ddb } from "../../shared/aws-clients.js";
import { publishDomainEvent } from "../../shared/publish-domain-event.js";

const READ_MODEL_TABLE = process.env.READ_MODEL_TABLE;

export const handler = async (event) => {
  console.info("project-order-state: invocada", { recordCount: event.Records.length });

  for (const record of event.Records) {
    if (record.eventName !== "INSERT") {
      console.debug("project-order-state: record ignorado", { eventName: record.eventName });
      continue;
    }

    const item = unmarshall(record.dynamodb.NewImage);
    console.debug("project-order-state: procesando evento", {
      orderId: item.orderId,
      eventType: item.eventType,
      version: item.version,
    });

    await processEvent(item);
  }
};

async function processEvent({ orderId, eventType, eventData, occurredAt }) {
  switch (eventType) {
    case "ORDER_SUBMITTED": {
      console.info("project-order-state: proyectando ORDER_SUBMITTED → RECEIVED", { orderId });

      await ddb.send(
        new PutCommand({
          TableName: READ_MODEL_TABLE,
          Item: {
            orderId,
            customerId: eventData.customerId,
            items: eventData.items,
            totalAmount: eventData.totalAmount,
            currency: eventData.currency,
            status: "ORDER_SUBMITTED",
            simulateInventoryFailure: eventData.simulateInventoryFailure,
            simulatePaymentFailure: eventData.simulatePaymentFailure,
            simulateFraudDetected: eventData.simulateFraudDetected,
            simulateCompleteOrderFailure: eventData.simulateCompleteOrderFailure,
            createdAt: occurredAt,
            updatedAt: occurredAt,
          },
        })
      );

      console.debug("project-order-state: read model actualizado a RECEIVED", { orderId });

      await publishDomainEvent({
        detailType: "OrderSubmitted",
        detail: {
          orderId,
          customerId: eventData.customerId,
          items: eventData.items,
          totalAmount: eventData.totalAmount,
          currency: eventData.currency,
          simulateInventoryFailure: eventData.simulateInventoryFailure,
          simulatePaymentFailure: eventData.simulatePaymentFailure,
          simulateFraudDetected: eventData.simulateFraudDetected ?? false,
          simulateCompleteOrderFailure: eventData.simulateCompleteOrderFailure ?? false,
        },
      });

      console.info("project-order-state: OrderSubmitted publicado en EventBridge", { orderId });
      break;
    }

    case "INVENTORY_RESERVED": {
      console.info("project-order-state: proyectando INVENTORY_RESERVED", { orderId });

      await ddb.send(
        new UpdateCommand({
          TableName: READ_MODEL_TABLE,
          Key: { orderId },
          UpdateExpression:
            "SET #status = :status, inventoryReservationId = :invId, updatedAt = :updatedAt",
          ExpressionAttributeNames: { "#status": "status" },
          ExpressionAttributeValues: {
            ":status": "INVENTORY_RESERVED",
            ":invId": eventData.inventoryReservationId,
            ":updatedAt": occurredAt,
          },
        })
      );

      console.info("project-order-state: read model actualizado a INVENTORY_RESERVED", { orderId });
      break;
    }

    case "FRAUD_CHECK_PASSED": {
      console.info("project-order-state: proyectando FRAUD_CHECK_PASSED", { orderId });

      await ddb.send(
        new UpdateCommand({
          TableName: READ_MODEL_TABLE,
          Key: { orderId },
          UpdateExpression: "SET #status = :status, updatedAt = :updatedAt",
          ExpressionAttributeNames: { "#status": "status" },
          ExpressionAttributeValues: {
            ":status": "FRAUD_CHECK_PASSED",
            ":updatedAt": occurredAt,
          },
        })
      );

      console.info("project-order-state: read model actualizado a FRAUD_CHECK_PASSED", { orderId });
      break;
    }

    case "PAYMENT_AUTHORIZED": {
      console.info("project-order-state: proyectando PAYMENT_AUTHORIZED", { orderId });

      await ddb.send(
        new UpdateCommand({
          TableName: READ_MODEL_TABLE,
          Key: { orderId },
          UpdateExpression:
            "SET #status = :status, paymentAuthorizationId = :payId, updatedAt = :updatedAt",
          ExpressionAttributeNames: { "#status": "status" },
          ExpressionAttributeValues: {
            ":status": "PAYMENT_AUTHORIZED",
            ":payId": eventData.paymentAuthorizationId,
            ":updatedAt": occurredAt,
          },
        })
      );

      console.info("project-order-state: read model actualizado a PAYMENT_AUTHORIZED", { orderId });
      break;
    }

    case "ORDER_COMPLETED": {
      console.info("project-order-state: proyectando ORDER_COMPLETED", { orderId });

      await ddb.send(
        new UpdateCommand({
          TableName: READ_MODEL_TABLE,
          Key: { orderId },
          UpdateExpression:
            "SET #status = :status, shippingRequestId = :shipId, updatedAt = :updatedAt",
          ExpressionAttributeNames: { "#status": "status" },
          ExpressionAttributeValues: {
            ":status": "ORDER_COMPLETED",
            ":shipId": eventData.shippingRequestId,
            ":updatedAt": occurredAt,
          },
        })
      );

      console.debug("project-order-state: read model actualizado a COMPLETED", { orderId });

      await publishDomainEvent({
        detailType: "OrderCompleted",
        detail: {
          orderId,
          customerId: eventData.customerId,
          totalAmount: eventData.totalAmount,
          shippingRequestId: eventData.shippingRequestId,
          status: "COMPLETED",
        },
      });

      console.info("project-order-state: OrderCompleted publicado en EventBridge", { orderId });
      break;
    }

    case "PAYMENT_REFUNDED": {
      console.info("project-order-state: proyectando PAYMENT_REFUNDED", { orderId });

      await ddb.send(
        new UpdateCommand({
          TableName: READ_MODEL_TABLE,
          Key: { orderId },
          UpdateExpression: "SET #status = :status, updatedAt = :updatedAt",
          ExpressionAttributeNames: { "#status": "status" },
          ExpressionAttributeValues: {
            ":status": "PAYMENT_REFUNDED",
            ":updatedAt": occurredAt,
          },
        })
      );

      console.info("project-order-state: read model actualizado a PAYMENT_REFUNDED", { orderId });
      break;
    }

    case "INVENTORY_RELEASED": {
      console.info("project-order-state: proyectando INVENTORY_RELEASED", { orderId });

      await ddb.send(
        new UpdateCommand({
          TableName: READ_MODEL_TABLE,
          Key: { orderId },
          UpdateExpression: "SET #status = :status, updatedAt = :updatedAt",
          ExpressionAttributeNames: { "#status": "status" },
          ExpressionAttributeValues: {
            ":status": "INVENTORY_RELEASED",
            ":updatedAt": occurredAt,
          },
        })
      );

      console.info("project-order-state: read model actualizado a INVENTORY_RELEASED", { orderId });
      break;
    }

    case "ORDER_FAILED": {
      console.info("project-order-state: proyectando ORDER_FAILED", { orderId });

      await ddb.send(
        new UpdateCommand({
          TableName: READ_MODEL_TABLE,
          Key: { orderId },
          UpdateExpression:
            "SET #status = :status, failureReason = :reason, updatedAt = :updatedAt",
          ExpressionAttributeNames: { "#status": "status" },
          ExpressionAttributeValues: {
            ":status": "ORDER_FAILED",
            ":reason": eventData.failureReason,
            ":updatedAt": occurredAt,
          },
        })
      );

      console.debug("project-order-state: read model actualizado a FAILED", { orderId });

      await publishDomainEvent({
        detailType: "OrderFailed",
        detail: {
          orderId,
          customerId: eventData.customerId,
          totalAmount: eventData.totalAmount,
          status: "FAILED",
          reason: eventData.failureReason,
        },
      });

      console.info("project-order-state: OrderFailed publicado en EventBridge", { orderId });
      break;
    }

    default:
      console.warn(
        `project-order-state: eventType desconocido "${eventType}" para orderId ${orderId}`
      );
  }
}
