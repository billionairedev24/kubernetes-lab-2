package com.k8sdemo.model;

import jakarta.persistence.*;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import java.time.LocalDateTime;

/**
 * JPA Entity — maps to the STUDENTS table in H2.
 *
 * @Entity   tells Hibernate this class is a database table.
 * @Table    optionally names the table (defaults to class name).
 * @Id       marks the primary key.
 * @GeneratedValue auto-increments the id.
 */
@Entity
@Table(name = "students")
public class Student {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @NotBlank(message = "Name is required")
    @Size(min = 2, max = 100, message = "Name must be 2–100 characters")
    @Column(nullable = false)
    private String name;

    @NotBlank(message = "Course is required")
    @Column(nullable = false)
    private String course;

    @NotBlank(message = "Email is required")
    @Column(nullable = false, unique = true)
    private String email;

    @Column(nullable = false)
    private String grade;  // A, B, C, D, F

    @Column(name = "enrolled_at", nullable = false)
    private LocalDateTime enrolledAt;

    @PrePersist
    protected void onCreate() {
        enrolledAt = LocalDateTime.now();
    }

    // ── Constructors ──────────────────────────────────────────────────

    public Student() {}

    public Student(String name, String course, String email, String grade) {
        this.name   = name;
        this.course = course;
        this.email  = email;
        this.grade  = grade;
    }

    // ── Getters & Setters ─────────────────────────────────────────────

    public Long getId()              { return id; }
    public void setId(Long id)       { this.id = id; }

    public String getName()              { return name; }
    public void setName(String name)     { this.name = name; }

    public String getCourse()                { return course; }
    public void setCourse(String course)     { this.course = course; }

    public String getEmail()             { return email; }
    public void setEmail(String email)   { this.email = email; }

    public String getGrade()             { return grade; }
    public void setGrade(String grade)   { this.grade = grade; }

    public LocalDateTime getEnrolledAt()               { return enrolledAt; }
    public void setEnrolledAt(LocalDateTime enrolledAt){ this.enrolledAt = enrolledAt; }
}
