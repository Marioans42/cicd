package com.saalab.api;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.net.InetAddress;
import java.util.HashMap;
import java.util.Map;

@RestController
public class InfoController {

    private final JdbcTemplate jdbc;

    public InfoController(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @GetMapping("/")
    public Map<String, Object> root() throws Exception {
        Map<String, Object> info = new HashMap<>();
        info.put("app", "CRUD App SAA Lab");
        info.put("instance_hostname", InetAddress.getLocalHost().getHostName());
        return info;
    }

    // Montre si on est connecté à la primary ou à la replica
    @GetMapping("/db-info")
    @Transactional(readOnly = true)   // → devrait taper la replica
    public Map<String, Object> dbInfoRead() {
        Map<String, Object> info = new HashMap<>();
        Boolean inRecovery = jdbc.queryForObject("SELECT pg_is_in_recovery()", Boolean.class);
        info.put("transaction", "readOnly");
        info.put("connected_to", Boolean.TRUE.equals(inRecovery) ? "REPLICA" : "PRIMARY");
        return info;
    }

    @GetMapping("/db-info-write")
    @Transactional   // → devrait taper la primary
    public Map<String, Object> dbInfoWrite() {
        Map<String, Object> info = new HashMap<>();
        Boolean inRecovery = jdbc.queryForObject("SELECT pg_is_in_recovery()", Boolean.class);
        info.put("transaction", "write");
        info.put("connected_to", Boolean.TRUE.equals(inRecovery) ? "REPLICA" : "PRIMARY");
        return info;
    }
}