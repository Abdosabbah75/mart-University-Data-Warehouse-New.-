import unittest
from management.data_quality.validation import validate_record
from management.data_quality.duplicate_detection import split_duplicates

class QualityTests(unittest.TestCase):
    def test_student_email(self):
        row={"student_id":"1","first_name":"A","last_name":"B","email":"bad"}
        self.assertIn("email has invalid format",validate_record("student",row))
    def test_payment_negative(self):
        row={"payment_id":"p1","student_id":"s1","payment_date":"2026-01-01","amount":-1,"currency":"EGP","payment_status":"paid"}
        self.assertIn("amount cannot be negative",validate_record("payment",row))
    def test_exam_score_range(self):
        row={"exam_result_id":"e1","student_id":"s1","course_id":"c1","exam_name":"Midterm","exam_date":"2026-01-01","score":110,"max_score":100}
        self.assertTrue(any("between" in e for e in validate_record("exam_result",row)))
    def test_duplicates(self):
        unique,dups=split_duplicates("student",[{"student_id":"1"},{"student_id":"1"},{"student_id":"2"}])
        self.assertEqual(len(unique),2); self.assertEqual(len(dups),1)
    def test_date_must_be_exact_iso_date(self):
        row={"enrollment_id":"e1","student_id":"s1","course_id":"c1","enrollment_date":"2026-01-01junk"}
        self.assertIn("enrollment_date must be YYYY-MM-DD",validate_record("enrollment",row))
    def test_payment_currency_length(self):
        row={"payment_id":"p1","student_id":"s1","payment_date":"2026-01-01","amount":10,"currency":"EG","payment_status":"paid"}
        self.assertIn("currency must be a 3-letter code",validate_record("payment",row))
    def test_non_finite_score_rejected(self):
        row={"exam_result_id":"e1","student_id":"s1","course_id":"c1","exam_name":"Final","exam_date":"2026-01-01","score":"NaN","max_score":100}
        self.assertIn("score must be a finite number",validate_record("exam_result",row))
if __name__=="__main__": unittest.main()
