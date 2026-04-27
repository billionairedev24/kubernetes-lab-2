package com.k8sdemo.controller;

import com.k8sdemo.model.Student;
import com.k8sdemo.service.StudentService;
import jakarta.validation.Valid;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.validation.BindingResult;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.util.List;
import java.util.Map;

/**
 * Web controller — maps HTTP routes to Thymeleaf template views.
 *
 * @Controller (not @RestController) means methods return VIEW NAMES,
 * not JSON. Spring looks for a template with that name in /templates/.
 *
 * @Value reads from:
 *   1. application.properties
 *   2. Environment variables (env var takes priority)
 *   3. Kubernetes ConfigMap / Secret (mounted as env vars)
 *
 * This is how we demonstrate Kubernetes config injection in the UI.
 */
@Controller
public class StudentController {

    private final StudentService studentService;

    // ── Values injected from ConfigMap / environment variables ─────────
    @Value("${app.name:Student Portal}")
    private String appName;

    @Value("${app.environment:local}")
    private String appEnvironment;

    @Value("${app.welcome.message:Welcome to the portal!}")
    private String welcomeMessage;

    // Injected from Kubernetes Secret (sensitive — not shown in full)
    @Value("${app.admin.username:admin}")
    private String adminUsername;

    // K8s Downward API — pod metadata injected at runtime
    @Value("${POD_NAME:local-machine}")
    private String podName;

    @Value("${POD_NAMESPACE:default}")
    private String podNamespace;

    @Value("${NODE_NAME:local-node}")
    private String nodeName;

    public StudentController(StudentService studentService) {
        this.studentService = studentService;
    }

    // ── Helper to add common attributes to every page ─────────────────
    private void addCommonAttributes(Model model) {
        model.addAttribute("appName",        appName);
        model.addAttribute("appEnvironment", appEnvironment);
        model.addAttribute("welcomeMessage", welcomeMessage);
        model.addAttribute("adminUsername",  adminUsername);
        model.addAttribute("podName",        podName);
        model.addAttribute("podNamespace",   podNamespace);
        model.addAttribute("nodeName",       nodeName);
        model.addAttribute("totalStudents",  studentService.totalCount());
    }

    // GET / ──────────────────────────────────────────────────────────────
    @GetMapping("/")
    public String home(Model model) {
        List<Student> students = studentService.findAll();
        addCommonAttributes(model);
        model.addAttribute("students", students);
        model.addAttribute("stats", studentService.statsFor(students));
        model.addAttribute("newStudent", new Student());
        return "index";  // → templates/index.html
    }

    // GET /search?name=... ───────────────────────────────────────────────
    @GetMapping("/search")
    public String search(@RequestParam(required = false) String name, Model model) {
        addCommonAttributes(model);
        List<Student> results = (name != null && !name.isBlank())
                ? studentService.search(name)
                : studentService.findAll();
        model.addAttribute("students",   results);
        model.addAttribute("stats",      studentService.statsFor(results));
        model.addAttribute("newStudent", new Student());
        model.addAttribute("searchTerm", name);
        return "index";
    }

    // GET /api/pod-info ──────────────────────────────────────────────────
    // Tiny JSON endpoint the dashboard polls so the K8s banner reflects
    // pod rotation without a full page refresh.
    @GetMapping("/api/pod-info")
    @ResponseBody
    public Map<String, Object> podInfo() {
        return Map.of(
                "podName",     podName,
                "podNamespace", podNamespace,
                "nodeName",    nodeName,
                "environment", appEnvironment,
                "totalStudents", studentService.totalCount()
        );
    }

    // POST /students/add ─────────────────────────────────────────────────
    @PostMapping("/students/add")
    public String addStudent(@Valid @ModelAttribute("newStudent") Student student,
                             BindingResult result,
                             RedirectAttributes redirect,
                             Model model) {
        if (result.hasErrors()) {
            List<Student> students = studentService.findAll();
            addCommonAttributes(model);
            model.addAttribute("students", students);
            model.addAttribute("stats", studentService.statsFor(students));
            return "index";
        }
        studentService.save(student);
        redirect.addFlashAttribute("successMsg", "Student '" + student.getName() + "' enrolled!");
        return "redirect:/";
    }

    // GET /api/students/{id} ─────────────────────────────────────────────
    // Backs the edit modal — returns the row as JSON.
    @GetMapping("/api/students/{id}")
    @ResponseBody
    public Student getStudent(@PathVariable Long id) {
        return studentService.findById(id)
                .orElseThrow(() -> new IllegalArgumentException("Student not found: " + id));
    }

    // PUT /api/students/{id} ─────────────────────────────────────────────
    // Modal form submits here. On validation failure returns HTTP 400 with
    // {"errors": {"field": "message", ...}} so the modal can render inline.
    @PutMapping("/api/students/{id}")
    @ResponseBody
    public ResponseEntity<?> updateStudent(@PathVariable Long id,
                                           @Valid @RequestBody Student student,
                                           BindingResult result) {
        if (result.hasErrors()) {
            Map<String, String> errors = new java.util.HashMap<>();
            result.getFieldErrors().forEach(fe ->
                    errors.put(fe.getField(), fe.getDefaultMessage()));
            return ResponseEntity.badRequest().body(Map.of("errors", errors));
        }
        student.setId(id);
        Student saved = studentService.save(student);
        return ResponseEntity.ok(saved);
    }

    // POST /students/delete/{id} ─────────────────────────────────────────
    @PostMapping("/students/delete/{id}")
    public String deleteStudent(@PathVariable Long id, RedirectAttributes redirect) {
        studentService.delete(id);
        redirect.addFlashAttribute("successMsg", "Student removed.");
        return "redirect:/";
    }

    // GET /info ──────────────────────────────────────────────────────────
    // Dedicated page showing all injected K8s config — great for teaching
    @GetMapping("/info")
    public String info(Model model) {
        addCommonAttributes(model);
        return "info";  // → templates/info.html
    }
}
