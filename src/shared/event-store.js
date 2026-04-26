import { PutCommand } from "@aws-sdk/lib-dynamodb";
import { ddb } from "./aws-clients.js";

const EVENT_STORE_TABLE = process.env.EVENT_STORE_TABLE;

export async function appendEvent({ orderId, version, eventType, eventData }) {
  await ddb.send(
    new PutCommand({
      TableName: EVENT_STORE_TABLE,
      Item: {
        orderId,
        version,
        eventType,
        eventData,
        occurredAt: new Date().toISOString(),
      },
      ConditionExpression:
        "attribute_not_exists(orderId) AND attribute_not_exists(#v)",
      ExpressionAttributeNames: {
        "#v": "version",
      },
    })
  );
}
