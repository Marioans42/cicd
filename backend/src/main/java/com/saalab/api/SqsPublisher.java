package com.saalab.api;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import software.amazon.awssdk.services.sqs.SqsClient;
import software.amazon.awssdk.services.sqs.model.SendMessageRequest;

import java.util.Map;

@Service
public class SqsPublisher {

    private static final Logger log = LoggerFactory.getLogger(SqsPublisher.class);

    private final SqsClient sqsClient;
    private final String queueUrl;
    private final ObjectMapper mapper;

    public SqsPublisher(
            @Value("${aws.sqs.queue-url:}") String queueUrl,
            ObjectMapper mapper) {
        this.sqsClient = SqsClient.create();
        this.queueUrl  = queueUrl;
        this.mapper    = mapper;
    }

    public void publish(String action, Product product) {
        // Chaîne vide = variable non définie (dev local) — on skip silencieusement
        if (queueUrl.isBlank()) return;

        try {
            String body = mapper.writeValueAsString(Map.of(
                    "action", action,
                    "product", Map.of(
                            "id",    product.getId(),
                            "name",  product.getName(),
                            "price", product.getPrice()
                    )
            ));
            sqsClient.sendMessage(SendMessageRequest.builder()
                    .queueUrl(queueUrl)
                    .messageBody(body)
                    .build());
        } catch (Exception e) {
            // Ne pas propager : l'API reste fonctionnelle si SQS est indisponible
            log.error("Failed to publish product event to SQS: {}", e.getMessage());
        }
    }
}
