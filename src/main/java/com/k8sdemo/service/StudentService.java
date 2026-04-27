package com.k8sdemo.service;

import com.k8sdemo.model.Student;
import com.k8sdemo.repository.StudentRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.stream.Collectors;

/**
 * Service layer — contains business logic.
 *
 * @Service  marks this as a Spring-managed bean (auto-discovered by @ComponentScan).
 * @Transactional ensures database operations either all succeed or all roll back.
 *
 * Controllers call this service — they never access the repository directly.
 * This separation makes testing and refactoring much easier.
 */
@Service
@Transactional
public class StudentService {

    private final StudentRepository repo;

    // Constructor injection (preferred over @Autowired field injection)
    public StudentService(StudentRepository repo) {
        this.repo = repo;
    }

    public List<Student> findAll() {
        return repo.findAll();
    }

    public Optional<Student> findById(Long id) {
        return repo.findById(id);
    }

    public Student save(Student student) {
        return repo.save(student);
    }

    public void delete(Long id) {
        repo.deleteById(id);
    }

    public List<Student> search(String name) {
        return repo.findByNameContainingIgnoreCase(name);
    }

    public long totalCount() {
        return repo.count();
    }

    public long countByCourse(String course) {
        return repo.countByCourse(course);
    }

    /**
     * Computes dashboard aggregates in Java where lambdas/streams actually work.
     * Thymeleaf/SpringEL has no Java-lambda syntax, so we precompute and pass
     * a single Stats record into the model.
     */
    public Stats statsFor(List<Student> students) {
        long gradeA = students.stream()
                .filter(s -> "A".equalsIgnoreCase(s.getGrade()))
                .count();

        Map<String, Long> gradeDist = students.stream()
                .filter(s -> s.getGrade() != null)
                .collect(Collectors.groupingBy(
                        s -> s.getGrade().toUpperCase(),
                        () -> new LinkedHashMap<>(),
                        Collectors.counting()));

        Map<String, Long> courseDist = students.stream()
                .filter(s -> s.getCourse() != null)
                .collect(Collectors.groupingBy(
                        Student::getCourse,
                        Collectors.counting()))
                .entrySet().stream()
                .sorted(Map.Entry.<String, Long>comparingByValue().reversed())
                .collect(Collectors.toMap(
                        Map.Entry::getKey,
                        Map.Entry::getValue,
                        (a, b) -> a,
                        LinkedHashMap::new));

        String topCourse = courseDist.keySet().stream().findFirst().orElse("—");
        int courses = courseDist.size();

        return new Stats(students.size(), gradeA, courses, topCourse,
                gradeDist, courseDist);
    }

    public record Stats(
            long showing,
            long gradeA,
            int courses,
            String topCourse,
            Map<String, Long> gradeDistribution,
            Map<String, Long> courseDistribution) {

        public long maxCourseCount() {
            return courseDistribution.values().stream()
                    .max(Comparator.naturalOrder()).orElse(1L);
        }

        public long countForGrade(String g) {
            return gradeDistribution.getOrDefault(g, 0L);
        }
    }
}
