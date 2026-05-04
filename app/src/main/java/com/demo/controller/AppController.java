package com.demo.controller;

import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.MeterRegistry;
import io.opentelemetry.api.trace.Span;
import io.opentelemetry.api.trace.Tracer;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

@RestController
@RequestMapping("/api")
public class AppController {

    private static final Logger log = LoggerFactory.getLogger(AppController.class);

    private final Tracer tracer;
    private final Counter requestCounter;

    @Value("${app.version:unknown}")
    private String appVersion;

    @Value("${app.environment:local}")
    private String environment;

    public AppController(Tracer tracer, MeterRegistry meterRegistry) {
        this.tracer = tracer;
        this.requestCounter = Counter.builder("app_requests_total")
                .description("Total number of API requests")
                .tag("endpoint", "/api/hello")
                .register(meterRegistry);
    }

    @GetMapping("/hello")
    public ResponseEntity<Map<String, String>> hello() {
        Span span = tracer.spanBuilder("hello-handler").startSpan();
        try {
            requestCounter.increment();
            log.info("Handling /api/hello request");
            return ResponseEntity.ok(Map.of(
                    "message", "Hello from Demo DevOps App",
                    "version", appVersion,
                    "environment", environment
            ));
        } finally {
            span.end();
        }
    }

    @GetMapping("/info")
    public ResponseEntity<Map<String, String>> info() {
        return ResponseEntity.ok(Map.of(
                "app", "demo-devops-app",
                "version", appVersion,
                "environment", environment,
                "java", System.getProperty("java.version")
        ));
    }
}
