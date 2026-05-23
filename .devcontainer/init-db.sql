-- Auto-create databases on PostgreSQL container first start

-- Primary database for application data
CREATE DATABASE ruby_on_rag;

-- Enable pgvector extension for primary database
\c ruby_on_rag;
CREATE EXTENSION IF NOT EXISTS vector;
