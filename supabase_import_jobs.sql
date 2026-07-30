-- Create import_jobs table
CREATE TABLE import_jobs (
  id uuid PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id uuid REFERENCES auth.users(id) NOT NULL,
  file_name text NOT NULL,
  row_count int NOT NULL,
  created_at timestamptz DEFAULT now()
);

ALTER TABLE import_jobs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can manage their own import jobs" 
ON import_jobs 
FOR ALL USING (auth.uid() = user_id);

-- Add import_job_id to expenses
ALTER TABLE expenses
ADD COLUMN import_job_id uuid REFERENCES import_jobs(id) ON DELETE CASCADE;
