import { GetCommand } from "@aws-sdk/lib-dynamodb";
import { ddb } from "./aws-clients.js";

const READ_MODEL_TABLE = process.env.READ_MODEL_TABLE;

export async function getOrder(orderId) {
  const response = await ddb.send(
    new GetCommand({
      TableName: READ_MODEL_TABLE,
      Key: { orderId },
    })
  );

  return response.Item;
}
