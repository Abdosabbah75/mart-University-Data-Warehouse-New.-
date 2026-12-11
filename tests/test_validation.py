import unittest

from src.validation import (
    remove_duplicate_students,
    split_valid_and_invalid,
    validate_student,
)


class StudentValidationTests(unittest.TestCase):
    def test_valid_student(self):
        record = {
            "student_id": 12, "first_name": "A", "last_name": "B",
            "email": "a.b@example.edu", "department": "Computing",
        }
        self.assertEqual(validate_student(record), [])

    def test_missing_required_field(self):
        record = {
            "student_id": 12, "first_name": "A", "last_name": "B",
            "email": "", "department": "Computing",
        }
        self.assertIn("email is required", validate_student(record))

    def test_invalid_email(self):
        record = {
            "student_id": 12, "first_name": "A", "last_name": "B",
            "email": "not-an-email", "department": "Computing",
        }
        self.assertIn("email has an invalid format", validate_student(record))

    def test_duplicate_detection(self):
        first = {"student_id": 12}
        second = {"student_id": 12}
        kept, duplicates = remove_duplicate_students([first, second])
        self.assertEqual(kept, [first])
        self.assertEqual(duplicates, [second])

    def test_split_valid_invalid(self):
        good = {
            "student_id": 12, "first_name": "A", "last_name": "B",
            "email": "a.b@example.edu", "department": "Computing",
        }
        bad = {"student_id": 13}
        valid, invalid = split_valid_and_invalid([good, bad])
        self.assertEqual(valid, [good])
        self.assertEqual(len(invalid), 1)


if __name__ == "__main__":
    unittest.main()
