package com.k8sdemo.controller;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.io.ClassPathResource;
import org.springframework.core.io.Resource;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;

import java.io.IOException;
import java.nio.file.Files;

/**
 * CheatsheetController — serves the K8s cheatsheet page and file downloads.
 *
 * Separated from StudentController to keep responsibilities clean.
 * This controller handles:
 *   GET /cheatsheet              → Thymeleaf HTML cheatsheet page
 *   GET /cheatsheet/download/md  → Download cheatsheet.md
 *   GET /cheatsheet/download/pdf → Download kubernetes-cheatsheet.pdf
 */
@Controller
public class CheatsheetController {

    @Value("${app.name:Student Portal}")
    private String appName;

    @Value("${app.environment:local}")
    private String appEnvironment;

    @Value("${POD_NAME:local-machine}")
    private String podName;

    @Value("${POD_NAMESPACE:default}")
    private String podNamespace;

    @Value("${NODE_NAME:local-node}")
    private String nodeName;

    // GET /cheatsheet ────────────────────────────────────────────────────
    @GetMapping("/cheatsheet")
    public String cheatsheet(Model model) {
        model.addAttribute("appName",        appName);
        model.addAttribute("appEnvironment", appEnvironment);
        model.addAttribute("podName",        podName);
        model.addAttribute("podNamespace",   podNamespace);
        model.addAttribute("nodeName",       nodeName);
        return "cheatsheet";  // → templates/cheatsheet.html
    }

    // GET /cheatsheet/download/md ────────────────────────────────────────
    // Serves the Markdown file as a download
    @GetMapping("/cheatsheet/download/md")
    public ResponseEntity<byte[]> downloadMarkdown() throws IOException {
        Resource resource = new ClassPathResource("static/kubernetes-cheatsheet.md");
        byte[] content = Files.readAllBytes(resource.getFile().toPath());

        return ResponseEntity.ok()
                .header(HttpHeaders.CONTENT_DISPOSITION, "attachment; filename=\"kubernetes-cheatsheet.md\"")
                .contentType(MediaType.TEXT_PLAIN)
                .body(content);
    }

    // GET /cheatsheet/download/pdf ───────────────────────────────────────
    // Serves the PDF as a download
    @GetMapping("/cheatsheet/download/pdf")
    public ResponseEntity<byte[]> downloadPdf() throws IOException {
        Resource resource = new ClassPathResource("static/kubernetes-cheatsheet.pdf");
        byte[] content = Files.readAllBytes(resource.getFile().toPath());

        return ResponseEntity.ok()
                .header(HttpHeaders.CONTENT_DISPOSITION, "attachment; filename=\"kubernetes-cheatsheet.pdf\"")
                .contentType(MediaType.APPLICATION_PDF)
                .body(content);
    }
}
