package com.saalab.lambda;

import com.amazonaws.services.lambda.runtime.Context;
import com.amazonaws.services.lambda.runtime.LambdaLogger;
import com.amazonaws.services.lambda.runtime.RequestHandler;
import com.amazonaws.services.lambda.runtime.events.SQSEvent;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.util.Map;

public class ProductProcessor implements RequestHandler<SQSEvent, Void> {

    private final ObjectMapper mapper = new ObjectMapper();

    @Override
    public Void handleRequest(SQSEvent event, Context context) {
        LambdaLogger logger = context.getLogger();

        for (SQSEvent.SQSMessage record : event.getRecords()) {
            try {
                Map<?, ?> body    = mapper.readValue(record.getBody(), Map.class);
                String action     = (String) body.get("action");
                Map<?, ?> product = (Map<?, ?>) body.get("product");

                logger.log(String.format(
                    "Product event | action=%s | id=%s | name=%s | price=%s%n",
                    action,
                    product.get("id"),
                    product.get("name"),
                    product.get("price")
                ));
            } catch (Exception e) {
                // On logue l'erreur mais on ne la propage pas :
                // une exception ici marquerait le message comme en échec
                // et déclencherait une nouvelle tentative (puis DLQ).
                logger.log("Failed to process record: " + e.getMessage() + "\n");
            }
        }

        return null;
    }
}
