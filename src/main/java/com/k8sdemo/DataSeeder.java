package com.k8sdemo;

import com.k8sdemo.model.Student;
import com.k8sdemo.repository.StudentRepository;
import org.springframework.boot.CommandLineRunner;
import org.springframework.stereotype.Component;

/**
 * Seeds the H2 database with sample students on every fresh startup.
 * CommandLineRunner.run() is called by Spring Boot after the context is ready.
 *
 * We only insert if the table is empty — so re-deploys don't duplicate data.
 */
@Component
public class DataSeeder implements CommandLineRunner {

    private final StudentRepository repo;

    public DataSeeder(StudentRepository repo) {
        this.repo = repo;
    }

    @Override
    public void run(String... args) {
        if (repo.count() > 0) return; // already seeded

        repo.save(new Student("Alice Johnson",   "Kubernetes Fundamentals", "alice@demo.com",   "A"));
        repo.save(new Student("Bob Martinez",    "Docker & Containers",     "bob@demo.com",     "B"));
        repo.save(new Student("Carol Smith",     "Kubernetes Fundamentals", "carol@demo.com",   "A"));
        repo.save(new Student("David Lee",       "Cloud Architecture",      "david@demo.com",   "C"));
        repo.save(new Student("Emma Wilson",     "Docker & Containers",     "emma@demo.com",    "A"));
        repo.save(new Student("Frank Davis",     "DevOps Pipelines",        "frank@demo.com",   "B"));
        repo.save(new Student("Grace Taylor",    "Cloud Architecture",      "grace@demo.com",   "A"));
        repo.save(new Student("Henry Brown",     "Kubernetes Fundamentals", "henry@demo.com",   "B"));

        System.out.println(">>> DataSeeder: inserted 8 sample students into H2.");
    }
}
