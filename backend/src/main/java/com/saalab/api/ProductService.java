package com.saalab.api;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import java.util.List;
import java.util.Optional;

@Service
public class ProductService {

    private final ProductRepository repository;
    private final SqsPublisher sqsPublisher;

    public ProductService(ProductRepository repository, SqsPublisher sqsPublisher) {
        this.repository   = repository;
        this.sqsPublisher = sqsPublisher;
    }

    // === ÉCRITURES → vont sur la PRIMARY ===

    @Transactional
    public Product create(Product product) {
        Product saved = repository.save(product);
        sqsPublisher.publish("CREATE", saved);
        return saved;
    }

    @Transactional
    public Product update(Long id, Product updated) {
        Product p = repository.findById(id)
            .orElseThrow(() -> new RuntimeException("Product not found"));
        p.setName(updated.getName());
        p.setPrice(updated.getPrice());
        Product saved = repository.save(p);
        sqsPublisher.publish("UPDATE", saved);
        return saved;
    }

    @Transactional
    public void delete(Long id) {
        repository.deleteById(id);
        Product ghost = new Product();
        ghost.setId(id);
        sqsPublisher.publish("DELETE", ghost);
    }

    // === LECTURES → vont sur la REPLICA ===

    @Transactional(readOnly = true)
    public List<Product> findAll() {
        return repository.findAll();
    }

    @Transactional(readOnly = true)
    public Optional<Product> findById(Long id) {
        return repository.findById(id);
    }
}