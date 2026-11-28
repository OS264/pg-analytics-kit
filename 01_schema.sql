-- 01_schema.sql
-- Multi-tenant SaaS events, subscriptions, and audit log schema
-- Supports range partitioning on event timestamps, primary/foreign keys,
-- check constraints, and composite indexes.

-- --------------------------------------------------------
-- Extension: pg_trgm for text similarity searches (optional)
-- --------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- --------------------------------------------------------
-- Table: tenants
-- --------------------------------------------------------
CREATE TABLE tenants (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(255) NOT NULL,
    slug VARCHAR(255) UNIQUE NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Trigger to keep updated_at current
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_tenants_updated_at
    BEFORE UPDATE ON tenants
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- --------------------------------------------------------
-- Table: subscriptions
-- --------------------------------------------------------
CREATE TABLE subscriptions (
    id BIGSERIAL PRIMARY KEY,
    tenant_id BIGINT NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    user_id VARCHAR(255) NOT NULL,
    plan VARCHAR(50) NOT NULL CHECK (plan IN ('free', 'pro', 'enterprise')),
    status VARCHAR(50) NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'cancelled', 'past_due', 'unpaid')),
    started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    ends_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT valid_subscription_dates
        CHECK (ends_at IS NULL OR ends_at > started_at)
);

CREATE OR REPLACE FUNCTION update_subscriptions_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_subscriptions_updated_at
    BEFORE UPDATE ON subscriptions
    FOR EACH ROW EXECUTE FUNCTION update_subscriptions_updated_at();

-- Indexes for subscription lookups
CREATE INDEX idx_subscriptions_tenant_id ON subscriptions (tenant_id);
CREATE INDEX idx_subscriptions_status ON subscriptions (status);
CREATE INDEX idx_subscriptions_plan_status ON subscriptions (plan, status);
CREATE INDEX idx_subscriptions_started_at ON subscriptions (started_at);

-- --------------------------------------------------------
-- Table: events (range-partitioned by event_timestamp)
-- --------------------------------------------------------
-- Master table (parent) for partitioned events table
CREATE TABLE events (
    id BIGSERIAL PRIMARY KEY,
    tenant_id BIGINT NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    user_id VARCHAR(255) NOT NULL,
    event_name VARCHAR(255) NOT NULL,
    event_data JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    -- Partition key; this column must exist on all partitions
    event_timestamp TIMESTAMPTZ NOT NULL
)
-- Default partition for events outside any range (keeps INSERTs working)
PARTITION BY RANGE (event_timestamp);

-- Create monthly partitions for the events table.
-- Adjust start/end values to match your data time range.
-- Example partitions for 2024-01 through 2025-12:
--
-- CREATE TABLE events_2024_01 PARTITION OF events
--     FOR VALUES FROM ('2024-01-01') TO ('2024-02-01');
-- CREATE TABLE events_2024_02 PARTITION OF events
--     FOR VALUES FROM ('2024-02-01') TO ('2024-03-01');
-- ... etc.

-- Sample range partitions (adjust as needed):
CREATE TABLE events_2024_01 PARTITION OF events
    FOR VALUES FROM ('2024-01-01') TO ('2024-02-01');

CREATE TABLE events_2024_02 PARTITION OF events
    FOR VALUES FROM ('2024-02-01') TO ('2024-03-01');

CREATE TABLE events_2024_03 PARTITION OF events
    FOR VALUES FROM ('2024-03-01') TO ('2024-04-01');

CREATE TABLE events_2024_04 PARTITION OF events
    FOR VALUES FROM ('2024-04-01') TO ('2024-05-01');

CREATE TABLE events_2024_05 PARTITION OF events
    FOR VALUES FROM ('2024-05-01') TO ('2024-06-01');

CREATE TABLE events_2024_06 PARTITION OF events
    FOR VALUES FROM ('2024-06-01') TO ('2024-07-01');

CREATE TABLE events_2024_07 PARTITION OF events
    FOR VALUES FROM ('2024-07-01') TO ('2024-08-01');

CREATE TABLE events_2024_08 PARTITION OF events
    FOR VALUES FROM ('2024-08-01') TO ('2024-09-01');

CREATE TABLE events_2024_09 PARTITION OF events
    FOR VALUES FROM ('2024-09-01') TO ('2024-10-01');

CREATE TABLE events_2024_10 PARTITION OF events
    FOR VALUES FROM ('2024-10-01') TO ('2024-11-01');

CREATE TABLE events_2024_11 PARTITION OF events
    FOR VALUES FROM ('2024-11-01') TO ('2024-12-01');

CREATE TABLE events_2024_12 PARTITION OF events
    FOR VALUES FROM ('2024-12-01') TO ('2025-01-01');

CREATE TABLE events_2025_01 PARTITION OF events
    FOR VALUES FROM ('2025-01-01') TO ('2025-02-01');

CREATE TABLE events_2025_02 PARTITION OF events
    FOR VALUES FROM ('2025-02-01') TO ('2025-03-01');

CREATE TABLE events_2025_03 PARTITION OF events
    FOR VALUES FROM ('2025-03-01') TO ('2025-04-01');

-- --------------------------------------------------------
-- Indexes on the partitioned events table (on the master)
-- --------------------------------------------------------
CREATE INDEX idx_events_tenant_timestamp ON events (tenant_id, event_timestamp);
CREATE INDEX idx_events_name_timestamp ON events (event_name, event_timestamp);
-- GIN index for JSONB event_data queries
CREATE INDEX idx_events_data_gist ON events USING GIST (event_data);
-- GIN for text search on event_name via pg_trgm
CREATE INDEX idx_events_name_trgm ON events USING GIST (event_name gist_trgm_ops);

-- --------------------------------------------------------
-- Table: audit_log
-- --------------------------------------------------------
-- General-purpose audit trail; each row records a change event.
-- tenant_id links to the tenant who owns the changed resource.
-- related_table / related_id allow referencing any table change.
-- --------------------------------------------------------
CREATE TABLE audit_log (
    id BIGSERIAL PRIMARY KEY,
    tenant_id BIGINT REFERENCES tenants(id) ON DELETE SET NULL,
    related_table VARCHAR(255) NOT NULL,
    related_id BIGINT NOT NULL,
    action VARCHAR(50) NOT NULL CHECK (action IN ('INSERT', 'UPDATE', 'DELETE')),
    old_values JSONB,
    new_values JSONB,
    changed_by VARCHAR(255),
    changed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    INDEX idx_audit_tenant_table (tenant_id, related_table),
    INDEX idx_audit_timestamp (changed_at)
);

-- --------------------------------------------------------
-- Table: schema_migrations
-- --------------------------------------------------------
-- Tracks applied schema changes for reproducibility.
-- --------------------------------------------------------
CREATE TABLE schema_migrations (
    version VARCHAR(255) NOT NULL UNIQUE,
    applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (version)
);

-- Insert a baseline migration record
INSERT INTO schema_migrations (version) VALUES ('2024_01_base_schema') ON CONFLICT DO NOTHING;

-- --------------------------------------------------------
-- Helpful comments
-- --------------------------------------------------------
COMMENT ON TABLE tenants IS 'SaaS tenant organizations';
COMMENT ON TABLE subscriptions IS 'User subscription plans and status';
COMMENT ON TABLE events IS 'Multi-tenant event data, range-partitioned by event_timestamp';
COMMENT ON TABLE audit_log IS 'General-purpose audit trail for changes';
COMMENT ON COLUMN events.event_timestamp 'Partition key; all partitions must include this column';