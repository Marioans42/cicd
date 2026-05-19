package com.saalab.api;

import org.springframework.data.jpa.repository.JpaRepository;

public interface ProductRepository extends JpaRepository<Product, Long> {
    // CRUD de base fourni automatiquement par Spring Data JPA
}