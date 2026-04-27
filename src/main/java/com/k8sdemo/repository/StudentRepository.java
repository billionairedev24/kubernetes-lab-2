package com.k8sdemo.repository;

import com.k8sdemo.model.Student;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;

/**
 * Spring Data JPA repository.
 *
 * By extending JpaRepository<Student, Long> we get these for FREE:
 *   save(), findById(), findAll(), deleteById(), count(), existsById() ...
 *
 * We can also declare method signatures and Spring generates the SQL:
 *   findByName("John") → SELECT * FROM students WHERE name = 'John'
 *   findByCourseOrderByNameAsc → SELECT * ... ORDER BY name
 *
 * No implementation class needed — Spring generates it at startup.
 */
@Repository
public interface StudentRepository extends JpaRepository<Student, Long> {

    List<Student> findByCourseIgnoreCase(String course);

    List<Student> findByGrade(String grade);

    List<Student> findByNameContainingIgnoreCase(String name);

    long countByCourse(String course);
}
