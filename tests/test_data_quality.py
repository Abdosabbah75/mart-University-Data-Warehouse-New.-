import unittest
from management.data_quality.validation import validate_record
from management.data_quality.duplicate_detection import split_duplicates

class QualityTests(unittest.TestCase):
 def test_student_email(self):
  self.assertIn("email has invalid format",validate_record("student",{"student_id":"1","first_name":"A","last_name":"B","email":"bad"}))
 def test_payment_negative(self):
  row={"payment_id":"p1","student_id":"s1","payment_date":"2026-01-01","amount":-1,"currency":"EGP","payment_status":"paid"}
  self.assertIn("amount cannot be negative",validate_record("payment",row))
 def test_exam_score_range(self):
  row={"exam_result_id":"e1","student_id":"s1","course_id":"c1","exam_name":"Midterm","exam_date":"2026-01-01","score":110,"max_score":100}
  self.assertTrue(any("between" in e for e in validate_record("exam_result",row)))
 def test_duplicates(self):
  unique,dups=split_duplicates("student",[{"student_id":"1"},{"student_id":"1"},{"student_id":"2"}])
  self.assertEqual(len(unique),2); self.assertEqual(len(dups),1)
if __name__=="__main__": unittest.main()
