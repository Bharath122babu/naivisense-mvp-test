"""Frozen PostgreSQL baseline for the Python/Postgres rebuild.

Revision ID: 0001_python_postgres
Revises: None
"""
from alembic import op

revision = "0001_python_postgres"
down_revision = None
branch_labels = None
depends_on = None

DDL = r'''
CREATE EXTENSION IF NOT EXISTS vector;

CREATE TABLE users (
	role VARCHAR(40) NOT NULL, 
	phone VARCHAR(20) NOT NULL, 
	email VARCHAR(254), 
	password_hash TEXT NOT NULL, 
	name VARCHAR(100) NOT NULL, 
	photo_url TEXT, 
	is_verified BOOLEAN NOT NULL, 
	center_id VARCHAR(24), 
	deleted_at TIMESTAMP WITH TIME ZONE, 
	deleted_by VARCHAR(24), 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	UNIQUE (email), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE SET NULL, 
	FOREIGN KEY(deleted_by) REFERENCES users (id) ON DELETE SET NULL
);

CREATE TABLE center_profiles (
	user_id VARCHAR(24) NOT NULL, 
	center_name VARCHAR(160) NOT NULL, 
	latitude FLOAT NOT NULL, 
	longitude FLOAT NOT NULL, 
	smtp_host VARCHAR(255), 
	smtp_port INTEGER NOT NULL, 
	smtp_secure BOOLEAN NOT NULL, 
	smtp_user VARCHAR(254), 
	smtp_password_encrypted TEXT, 
	google_email VARCHAR(254), 
	google_refresh_token_encrypted TEXT, 
	google_connected_at TIMESTAMP WITH TIME ZONE, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (user_id), 
	FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE
);

CREATE TABLE children (
	name VARCHAR(120) NOT NULL, 
	nickname VARCHAR(120), 
	dob TIMESTAMP WITH TIME ZONE NOT NULL, 
	gender VARCHAR(16) NOT NULL, 
	photo_url TEXT, 
	diagnosis JSONB NOT NULL, 
	severity VARCHAR(20), 
	primary_concerns JSONB NOT NULL, 
	therapy_targets JSONB NOT NULL, 
	parent_id VARCHAR(24) NOT NULL, 
	center_id VARCHAR(24) NOT NULL, 
	medical JSONB NOT NULL, 
	emergency_contact JSONB NOT NULL, 
	documents JSONB NOT NULL, 
	home_context JSONB NOT NULL, 
	goals_context JSONB NOT NULL, 
	parent_email VARCHAR(254), 
	consent_record JSONB NOT NULL, 
	functional_baseline JSONB NOT NULL, 
	nutrition_profile JSONB NOT NULL, 
	previous_therapy JSONB NOT NULL, 
	deleted_at TIMESTAMP WITH TIME ZONE, 
	deleted_by VARCHAR(24), 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(parent_id) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(deleted_by) REFERENCES users (id) ON DELETE SET NULL
);

CREATE TABLE knowledge_documents (
	center_id VARCHAR(24), 
	uploaded_by VARCHAR(24) NOT NULL, 
	title VARCHAR(255) NOT NULL, 
	source TEXT, 
	mime_type VARCHAR(120), 
	metadata_json JSONB NOT NULL, 
	visibility VARCHAR(24) NOT NULL, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(uploaded_by) REFERENCES users (id) ON DELETE RESTRICT
);

CREATE TABLE notifications (
	center_id VARCHAR(24) NOT NULL, 
	user_id VARCHAR(24) NOT NULL, 
	type VARCHAR(40) NOT NULL, 
	title VARCHAR(200) NOT NULL, 
	body TEXT NOT NULL, 
	read BOOLEAN NOT NULL, 
	data JSONB NOT NULL, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE
);

CREATE TABLE parent_profiles (
	user_id VARCHAR(24) NOT NULL, 
	center_id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (user_id), 
	FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE
);

CREATE TABLE refresh_sessions (
	user_id VARCHAR(24) NOT NULL, 
	token_hash VARCHAR(64) NOT NULL, 
	expires_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	revoked_at TIMESTAMP WITH TIME ZONE, 
	replaced_by VARCHAR(24), 
	user_agent TEXT, 
	ip_address VARCHAR(64), 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE
);

CREATE TABLE session_timings (
	center_id VARCHAR(24) NOT NULL, 
	therapist_id VARCHAR(24) NOT NULL, 
	day INTEGER NOT NULL, 
	from_time VARCHAR(5) NOT NULL, 
	to_time VARCHAR(5) NOT NULL, 
	mode VARCHAR(16) NOT NULL, 
	capacity INTEGER NOT NULL, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(therapist_id) REFERENCES users (id) ON DELETE CASCADE
);

CREATE TABLE system_settings (
	center_id VARCHAR(24) NOT NULL, 
	key VARCHAR(120) NOT NULL, 
	value JSONB NOT NULL, 
	updated_by VARCHAR(24) NOT NULL, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT uq_setting_center_key UNIQUE (center_id, key), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(updated_by) REFERENCES users (id) ON DELETE RESTRICT
);

CREATE TABLE therapist_profiles (
	user_id VARCHAR(24) NOT NULL, 
	center_id VARCHAR(24) NOT NULL, 
	dob TIMESTAMP WITH TIME ZONE, 
	gender VARCHAR(20), 
	qualification VARCHAR(255) NOT NULL, 
	certifications JSONB NOT NULL, 
	years_experience INTEGER NOT NULL, 
	workplace_type VARCHAR(32) NOT NULL, 
	organization_name VARCHAR(255), 
	license_number VARCHAR(128), 
	age_groups JSONB NOT NULL, 
	conditions_handled JSONB NOT NULL, 
	therapy_methods JSONB NOT NULL, 
	session_modes JSONB NOT NULL, 
	session_duration INTEGER NOT NULL, 
	degree_certificate_url TEXT, 
	identity_proof_url TEXT, 
	identity_proof_type VARCHAR(32), 
	mail_smtp_email VARCHAR(254), 
	mail_password_encrypted TEXT, 
	mail_provider VARCHAR(20), 
	available_slots JSONB NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (user_id), 
	FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE
);

CREATE TABLE ai_calls (
	center_id VARCHAR(24) NOT NULL, 
	called_by VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24), 
	endpoint VARCHAR(120) NOT NULL, 
	model VARCHAR(100) NOT NULL, 
	input_tokens INTEGER NOT NULL, 
	output_tokens INTEGER NOT NULL, 
	latency_ms INTEGER NOT NULL, 
	prompt_id VARCHAR(128), 
	redacted_request JSONB NOT NULL, 
	response_summary TEXT NOT NULL, 
	cost_usd FLOAT NOT NULL, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(called_by) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE SET NULL
);

CREATE TABLE ai_drafts (
	center_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24) NOT NULL, 
	generated_by VARCHAR(24) NOT NULL, 
	type VARCHAR(50) NOT NULL, 
	status VARCHAR(16) NOT NULL, 
	content TEXT NOT NULL, 
	structured_content JSONB, 
	model_used VARCHAR(100), 
	prompt_hash VARCHAR(128), 
	approved_by VARCHAR(24), 
	approved_at TIMESTAMP WITH TIME ZONE, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE, 
	FOREIGN KEY(generated_by) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(approved_by) REFERENCES users (id) ON DELETE SET NULL
);

CREATE TABLE alerts (
	center_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24) NOT NULL, 
	raised_by VARCHAR(24) NOT NULL, 
	type VARCHAR(40) NOT NULL, 
	description TEXT NOT NULL, 
	severity VARCHAR(16) NOT NULL, 
	priority VARCHAR(16) NOT NULL, 
	category VARCHAR(40) NOT NULL, 
	source VARCHAR(40) NOT NULL, 
	status VARCHAR(20) NOT NULL, 
	resolved_by VARCHAR(24), 
	resolution_note TEXT, 
	linked_video_id VARCHAR(24), 
	weekly_tracking_date TIMESTAMP WITH TIME ZONE, 
	acknowledged_at TIMESTAMP WITH TIME ZONE, 
	resolved_at TIMESTAMP WITH TIME ZONE, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE, 
	FOREIGN KEY(raised_by) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(resolved_by) REFERENCES users (id) ON DELETE SET NULL
);

CREATE TABLE assessments (
	center_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24) NOT NULL, 
	type VARCHAR(20) NOT NULL, 
	date TIMESTAMP WITH TIME ZONE NOT NULL, 
	assessed_by VARCHAR(24) NOT NULL, 
	is_complete BOOLEAN NOT NULL, 
	domain_data JSONB NOT NULL, 
	domain_scores JSONB NOT NULL, 
	overall_score_pct FLOAT NOT NULL, 
	developmental_quotient FLOAT NOT NULL, 
	risk_level VARCHAR(16) NOT NULL, 
	general_notes TEXT NOT NULL, 
	previous JSONB, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE, 
	FOREIGN KEY(assessed_by) REFERENCES users (id) ON DELETE RESTRICT
);

CREATE TABLE chat_threads (
	center_id VARCHAR(24) NOT NULL, 
	parent_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24), 
	title VARCHAR(200), 
	is_active BOOLEAN NOT NULL, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(parent_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE SET NULL
);

CREATE TABLE child_therapists (
	child_id VARCHAR(24) NOT NULL, 
	therapist_id VARCHAR(24) NOT NULL, 
	therapy_type VARCHAR(40) NOT NULL, 
	schedule JSONB NOT NULL, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT uq_child_therapist_type UNIQUE (child_id, therapist_id, therapy_type), 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE, 
	FOREIGN KEY(therapist_id) REFERENCES users (id) ON DELETE CASCADE
);

CREATE TABLE concerns (
	center_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24) NOT NULL, 
	created_by VARCHAR(24) NOT NULL, 
	created_by_role VARCHAR(40) NOT NULL, 
	category VARCHAR(40) NOT NULL, 
	description TEXT NOT NULL, 
	status VARCHAR(20) NOT NULL, 
	resolved_by VARCHAR(24), 
	resolution TEXT, 
	resolved_at TIMESTAMP WITH TIME ZONE, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE, 
	FOREIGN KEY(created_by) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(resolved_by) REFERENCES users (id) ON DELETE SET NULL
);

CREATE TABLE diet_requests (
	center_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24) NOT NULL, 
	requested_by VARCHAR(24) NOT NULL, 
	requested_by_role VARCHAR(40) NOT NULL, 
	assigned_dietician_id VARCHAR(24), 
	reason TEXT NOT NULL, 
	status VARCHAR(24) NOT NULL, 
	notes TEXT, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE, 
	FOREIGN KEY(requested_by) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(assigned_dietician_id) REFERENCES users (id) ON DELETE SET NULL
);

CREATE TABLE goals (
	center_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24) NOT NULL, 
	created_by VARCHAR(24) NOT NULL, 
	title VARCHAR(200) NOT NULL, 
	description TEXT, 
	priority INTEGER NOT NULL, 
	status VARCHAR(20) NOT NULL, 
	accepted_by VARCHAR(24), 
	accepted_at TIMESTAMP WITH TIME ZONE, 
	target_date TIMESTAMP WITH TIME ZONE, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE, 
	FOREIGN KEY(created_by) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(accepted_by) REFERENCES users (id) ON DELETE SET NULL
);

CREATE TABLE knowledge_chunks (
	document_id VARCHAR(24) NOT NULL, 
	center_id VARCHAR(24), 
	chunk_index INTEGER NOT NULL, 
	content TEXT NOT NULL, 
	embedding_json JSONB NOT NULL, 
	metadata_json JSONB NOT NULL, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT uq_doc_chunk UNIQUE (document_id, chunk_index), 
	FOREIGN KEY(document_id) REFERENCES knowledge_documents (id) ON DELETE CASCADE, 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE
);

CREATE TABLE sessions (
	center_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24) NOT NULL, 
	therapist_id VARCHAR(24) NOT NULL, 
	scheduled_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	end_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	type VARCHAR(40) NOT NULL, 
	mode VARCHAR(16) NOT NULL, 
	duration_min INTEGER NOT NULL, 
	status VARCHAR(20) NOT NULL, 
	meeting_link TEXT, 
	calendar_event_id VARCHAR(255), 
	calendar_provider VARCHAR(32), 
	calendar_synced_at TIMESTAMP WITH TIME ZONE, 
	offline_location TEXT, 
	notes JSONB NOT NULL, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE, 
	FOREIGN KEY(therapist_id) REFERENCES users (id) ON DELETE RESTRICT
);

CREATE TABLE verifications (
	center_id VARCHAR(24) NOT NULL, 
	log_id VARCHAR(24) NOT NULL, 
	log_type VARCHAR(20) NOT NULL, 
	child_id VARCHAR(24) NOT NULL, 
	verified_by VARCHAR(24), 
	status VARCHAR(20) NOT NULL, 
	remarks TEXT, 
	verified_at TIMESTAMP WITH TIME ZONE, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT uq_verification_log UNIQUE (log_id, log_type), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE, 
	FOREIGN KEY(verified_by) REFERENCES users (id) ON DELETE SET NULL
);

CREATE TABLE attendance (
	center_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24) NOT NULL, 
	session_id VARCHAR(24), 
	date TIMESTAMP WITH TIME ZONE NOT NULL, 
	status VARCHAR(16) NOT NULL, 
	marked_by VARCHAR(24) NOT NULL, 
	source VARCHAR(24) NOT NULL, 
	location JSONB NOT NULL, 
	notes TEXT, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT uq_attendance_session UNIQUE (session_id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE, 
	FOREIGN KEY(session_id) REFERENCES sessions (id) ON DELETE SET NULL, 
	FOREIGN KEY(marked_by) REFERENCES users (id) ON DELETE RESTRICT
);

CREATE TABLE chat_messages (
	thread_id VARCHAR(24) NOT NULL, 
	role VARCHAR(16) NOT NULL, 
	content TEXT NOT NULL, 
	input_tokens INTEGER NOT NULL, 
	output_tokens INTEGER NOT NULL, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(thread_id) REFERENCES chat_threads (id) ON DELETE CASCADE
);

CREATE TABLE diet_plans (
	center_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24) NOT NULL, 
	therapist_id VARCHAR(24) NOT NULL, 
	title VARCHAR(200) NOT NULL, 
	description TEXT NOT NULL, 
	start_date TIMESTAMP WITH TIME ZONE NOT NULL, 
	end_date TIMESTAMP WITH TIME ZONE NOT NULL, 
	general_guidelines JSONB NOT NULL, 
	meals JSONB NOT NULL, 
	dos JSONB NOT NULL, 
	donts JSONB NOT NULL, 
	caregiver_instructions JSONB NOT NULL, 
	safety JSONB NOT NULL, 
	notes TEXT NOT NULL, 
	is_active BOOLEAN NOT NULL, 
	draft_id VARCHAR(24), 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE, 
	FOREIGN KEY(therapist_id) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(draft_id) REFERENCES ai_drafts (id) ON DELETE SET NULL
);

CREATE TABLE home_plans (
	center_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24) NOT NULL, 
	therapist_id VARCHAR(24) NOT NULL, 
	title VARCHAR(200) NOT NULL, 
	description TEXT NOT NULL, 
	general_guidelines JSONB NOT NULL, 
	dos JSONB NOT NULL, 
	donts JSONB NOT NULL, 
	caregiver_instructions JSONB NOT NULL, 
	safety JSONB NOT NULL, 
	notes TEXT NOT NULL, 
	start_date TIMESTAMP WITH TIME ZONE NOT NULL, 
	end_date TIMESTAMP WITH TIME ZONE NOT NULL, 
	tasks JSONB NOT NULL, 
	ai_draft_diff JSONB, 
	is_active BOOLEAN NOT NULL, 
	draft_id VARCHAR(24), 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE, 
	FOREIGN KEY(therapist_id) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(draft_id) REFERENCES ai_drafts (id) ON DELETE SET NULL
);

CREATE TABLE payments (
	center_id VARCHAR(24) NOT NULL, 
	parent_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24), 
	session_id VARCHAR(24), 
	type VARCHAR(32) NOT NULL, 
	amount_paise INTEGER NOT NULL, 
	currency VARCHAR(8) NOT NULL, 
	status VARCHAR(20) NOT NULL, 
	razorpay_order_id VARCHAR(120), 
	razorpay_payment_id VARCHAR(120), 
	notes TEXT, 
	paid_at TIMESTAMP WITH TIME ZONE, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(parent_id) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE SET NULL, 
	FOREIGN KEY(session_id) REFERENCES sessions (id) ON DELETE SET NULL
);

CREATE TABLE reviews (
	center_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24) NOT NULL, 
	review_type VARCHAR(20) NOT NULL, 
	created_by VARCHAR(24) NOT NULL, 
	period_start TIMESTAMP WITH TIME ZONE NOT NULL, 
	period_end TIMESTAMP WITH TIME ZONE NOT NULL, 
	text_observations TEXT NOT NULL, 
	admin_notes TEXT, 
	video_ids JSONB NOT NULL, 
	assessment_id VARCHAR(24), 
	status VARCHAR(20) NOT NULL, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE, 
	FOREIGN KEY(created_by) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(assessment_id) REFERENCES assessments (id) ON DELETE SET NULL
);

CREATE TABLE home_task_logs (
	center_id VARCHAR(24) NOT NULL, 
	home_plan_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24) NOT NULL, 
	task_id VARCHAR(80) NOT NULL, 
	logged_by VARCHAR(24) NOT NULL, 
	status VARCHAR(20) NOT NULL, 
	notes TEXT, 
	evidence_url TEXT, 
	logged_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(home_plan_id) REFERENCES home_plans (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE, 
	FOREIGN KEY(logged_by) REFERENCES users (id) ON DELETE RESTRICT
);

CREATE TABLE meal_logs (
	center_id VARCHAR(24) NOT NULL, 
	diet_plan_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24) NOT NULL, 
	meal_id VARCHAR(80) NOT NULL, 
	logged_by VARCHAR(24) NOT NULL, 
	status VARCHAR(20) NOT NULL, 
	notes TEXT, 
	logged_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(diet_plan_id) REFERENCES diet_plans (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE, 
	FOREIGN KEY(logged_by) REFERENCES users (id) ON DELETE RESTRICT
);

CREATE TABLE videos (
	center_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24), 
	uploaded_by VARCHAR(24) NOT NULL, 
	uploaded_by_role VARCHAR(40) NOT NULL, 
	title VARCHAR(200) NOT NULL, 
	description TEXT, 
	category VARCHAR(40) NOT NULL, 
	url TEXT NOT NULL, 
	thumbnail_url TEXT, 
	storage_key TEXT NOT NULL, 
	linked_alert_id VARCHAR(24), 
	linked_concern_id VARCHAR(24), 
	linked_review_id VARCHAR(24), 
	visibility VARCHAR(24) NOT NULL, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(center_id) REFERENCES users (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE SET NULL, 
	FOREIGN KEY(uploaded_by) REFERENCES users (id) ON DELETE RESTRICT, 
	FOREIGN KEY(linked_alert_id) REFERENCES alerts (id) ON DELETE SET NULL, 
	FOREIGN KEY(linked_concern_id) REFERENCES concerns (id) ON DELETE SET NULL, 
	FOREIGN KEY(linked_review_id) REFERENCES reviews (id) ON DELETE SET NULL
);

CREATE TABLE video_assignments (
	video_id VARCHAR(24) NOT NULL, 
	child_id VARCHAR(24) NOT NULL, 
	id VARCHAR(24) NOT NULL, 
	created_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	updated_at TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT uq_video_child UNIQUE (video_id, child_id), 
	FOREIGN KEY(video_id) REFERENCES videos (id) ON DELETE CASCADE, 
	FOREIGN KEY(child_id) REFERENCES children (id) ON DELETE CASCADE
);

CREATE UNIQUE INDEX ix_users_phone ON users (phone);

CREATE INDEX ix_users_role ON users (role);

CREATE INDEX ix_users_deleted_at ON users (deleted_at);

CREATE INDEX ix_users_center_id ON users (center_id);

CREATE INDEX ix_children_parent_id ON children (parent_id);

CREATE INDEX ix_children_center_id ON children (center_id);

CREATE INDEX ix_children_deleted_at ON children (deleted_at);

CREATE INDEX ix_knowledge_documents_center_id ON knowledge_documents (center_id);

CREATE INDEX ix_notifications_read ON notifications (read);

CREATE INDEX ix_notifications_user_id ON notifications (user_id);

CREATE INDEX ix_notifications_center_id ON notifications (center_id);

CREATE INDEX ix_parent_profiles_center_id ON parent_profiles (center_id);

CREATE INDEX ix_refresh_sessions_expires_at ON refresh_sessions (expires_at);

CREATE UNIQUE INDEX ix_refresh_sessions_token_hash ON refresh_sessions (token_hash);

CREATE INDEX ix_refresh_sessions_user_id ON refresh_sessions (user_id);

CREATE INDEX ix_session_timings_therapist_id ON session_timings (therapist_id);

CREATE INDEX ix_session_timings_center_id ON session_timings (center_id);

CREATE INDEX ix_system_settings_center_id ON system_settings (center_id);

CREATE INDEX ix_therapist_profiles_center_id ON therapist_profiles (center_id);

CREATE INDEX ix_ai_calls_center_id ON ai_calls (center_id);

CREATE INDEX ix_ai_drafts_child_id ON ai_drafts (child_id);

CREATE INDEX ix_ai_drafts_type ON ai_drafts (type);

CREATE INDEX ix_ai_drafts_status ON ai_drafts (status);

CREATE INDEX ix_ai_drafts_center_id ON ai_drafts (center_id);

CREATE INDEX ix_alerts_center_id ON alerts (center_id);

CREATE INDEX ix_alerts_status ON alerts (status);

CREATE INDEX ix_alerts_child_id ON alerts (child_id);

CREATE INDEX ix_assessments_child_id ON assessments (child_id);

CREATE INDEX ix_assessments_center_id ON assessments (center_id);

CREATE INDEX ix_chat_threads_parent_id ON chat_threads (parent_id);

CREATE INDEX ix_chat_threads_center_id ON chat_threads (center_id);

CREATE INDEX ix_child_therapists_therapist_id ON child_therapists (therapist_id);

CREATE INDEX ix_child_therapists_child_id ON child_therapists (child_id);

CREATE INDEX ix_concerns_status ON concerns (status);

CREATE INDEX ix_concerns_center_id ON concerns (center_id);

CREATE INDEX ix_concerns_child_id ON concerns (child_id);

CREATE INDEX ix_diet_requests_child_id ON diet_requests (child_id);

CREATE INDEX ix_diet_requests_center_id ON diet_requests (center_id);

CREATE INDEX ix_diet_requests_status ON diet_requests (status);

CREATE INDEX ix_goals_center_id ON goals (center_id);

CREATE INDEX ix_goals_status ON goals (status);

CREATE INDEX ix_goals_child_id ON goals (child_id);

CREATE INDEX ix_knowledge_chunks_center_id ON knowledge_chunks (center_id);

CREATE INDEX ix_knowledge_chunks_document_id ON knowledge_chunks (document_id);

CREATE INDEX ix_sessions_status ON sessions (status);

CREATE INDEX ix_sessions_therapist_window ON sessions (therapist_id, scheduled_at, end_at);

CREATE INDEX ix_sessions_scheduled_at ON sessions (scheduled_at);

CREATE INDEX ix_sessions_center_id ON sessions (center_id);

CREATE INDEX ix_sessions_child_window ON sessions (child_id, scheduled_at, end_at);

CREATE INDEX ix_sessions_child_id ON sessions (child_id);

CREATE INDEX ix_sessions_end_at ON sessions (end_at);

CREATE INDEX ix_sessions_therapist_id ON sessions (therapist_id);

CREATE INDEX ix_verifications_child_id ON verifications (child_id);

CREATE INDEX ix_verifications_center_id ON verifications (center_id);

CREATE INDEX ix_verifications_status ON verifications (status);

CREATE INDEX ix_verifications_log_id ON verifications (log_id);

CREATE INDEX ix_attendance_date ON attendance (date);

CREATE INDEX ix_attendance_child_id ON attendance (child_id);

CREATE INDEX ix_attendance_center_id ON attendance (center_id);

CREATE INDEX ix_attendance_session_id ON attendance (session_id);

CREATE INDEX ix_chat_messages_thread_id ON chat_messages (thread_id);

CREATE INDEX ix_diet_plans_child_id ON diet_plans (child_id);

CREATE INDEX ix_diet_plans_is_active ON diet_plans (is_active);

CREATE INDEX ix_diet_plans_center_id ON diet_plans (center_id);

CREATE UNIQUE INDEX uq_diet_plan_one_active ON diet_plans (child_id) WHERE is_active IS true;

CREATE UNIQUE INDEX uq_home_plan_one_active ON home_plans (child_id) WHERE is_active IS true;

CREATE INDEX ix_home_plans_child_id ON home_plans (child_id);

CREATE INDEX ix_home_plans_is_active ON home_plans (is_active);

CREATE INDEX ix_home_plans_center_id ON home_plans (center_id);

CREATE INDEX ix_payments_status ON payments (status);

CREATE INDEX ix_payments_center_id ON payments (center_id);

CREATE INDEX ix_payments_parent_id ON payments (parent_id);

CREATE INDEX ix_reviews_child_id ON reviews (child_id);

CREATE INDEX ix_reviews_center_id ON reviews (center_id);

CREATE INDEX ix_home_task_logs_home_plan_id ON home_task_logs (home_plan_id);

CREATE INDEX ix_home_task_logs_child_id ON home_task_logs (child_id);

CREATE INDEX ix_home_task_logs_center_id ON home_task_logs (center_id);

CREATE INDEX ix_home_task_logs_task_id ON home_task_logs (task_id);

CREATE INDEX ix_meal_logs_center_id ON meal_logs (center_id);

CREATE INDEX ix_meal_logs_meal_id ON meal_logs (meal_id);

CREATE INDEX ix_meal_logs_child_id ON meal_logs (child_id);

CREATE INDEX ix_meal_logs_diet_plan_id ON meal_logs (diet_plan_id);

CREATE INDEX ix_videos_child_id ON videos (child_id);

CREATE INDEX ix_videos_center_id ON videos (center_id);

CREATE INDEX ix_video_assignments_child_id ON video_assignments (child_id);

CREATE INDEX ix_video_assignments_video_id ON video_assignments (video_id);

ALTER TABLE knowledge_chunks ADD COLUMN IF NOT EXISTS embedding vector(768);

CREATE INDEX IF NOT EXISTS ix_knowledge_chunks_embedding_hnsw ON knowledge_chunks USING hnsw (embedding vector_cosine_ops);

CREATE INDEX IF NOT EXISTS ix_knowledge_chunks_center_embedding ON knowledge_chunks (center_id) WHERE embedding IS NOT NULL;
'''

def upgrade():
    # Static SQL by design: this migration never imports live ORM metadata.
    for statement in [s.strip() for s in DDL.split(";\n") if s.strip()]:
        op.execute(statement)

TABLES = [
    "chat_messages", "video_assignments", "verifications", "meal_logs", "home_task_logs",
    "attendance", "payments", "reviews", "videos", "goals", "concerns", "alerts",
    "diet_requests", "sessions", "diet_plans", "home_plans", "assessments", "ai_drafts",
    "ai_calls", "child_therapists", "knowledge_chunks", "chat_threads", "notifications",
    "session_timings", "system_settings", "knowledge_documents", "children",
    "therapist_profiles", "parent_profiles", "center_profiles", "refresh_sessions", "users",
]

def downgrade():
    # Drop only NaiviSense-owned tables. Never destroy the entire public schema.
    for table in TABLES:
        op.execute(f'DROP TABLE IF EXISTS "{table}" CASCADE')
