--
-- PostgreSQL database dump
--


-- Dumped from database version 18.6
-- Dumped by pg_dump version 18.6

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: payment_method; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.payment_method AS ENUM (
    'cash',
    'bank_transfer',
    'online'
);


--
-- Name: audit_row_change(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_row_change() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  actor int := NULLIF(current_setting('app.current_employee', true), '')::int;
BEGIN
  IF TG_OP = 'DELETE' THEN
    INSERT INTO audit_log (table_name, row_pk, action, changed_by, old_data)
    VALUES (TG_TABLE_NAME, to_jsonb(OLD) ->> TG_ARGV[0], 'DELETE', actor, to_jsonb(OLD));
    RETURN OLD;
  ELSE
    INSERT INTO audit_log (table_name, row_pk, action, changed_by, old_data, new_data)
    VALUES (TG_TABLE_NAME, to_jsonb(OLD) ->> TG_ARGV[0], 'UPDATE', actor, to_jsonb(OLD), to_jsonb(NEW));
    RETURN NEW;
  END IF;
END $$;


--
-- Name: fn_audit(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_audit() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
    pk   text := TG_ARGV[0];
    emp  integer;
    rec  jsonb;
BEGIN
    IF TG_OP = 'UPDATE' AND to_jsonb(OLD) = to_jsonb(NEW) THEN
        RETURN NULL;                              -- nothing actually changed
    END IF;

    rec := CASE WHEN TG_OP = 'DELETE' THEN to_jsonb(OLD) ELSE to_jsonb(NEW) END;

    emp := COALESCE(
        nullif(current_setting('app.current_employee', true), '')::int,
        (rec ->> 'entered_by')::int
    );

    INSERT INTO audit_log (table_name, record_id, action, old_data, new_data, changed_by)
    VALUES (
        TG_TABLE_NAME,
        (rec ->> pk)::bigint,
        TG_OP,
        CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END,
        CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END,
        emp
    );
    RETURN NULL;
END $$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: app_user; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_user (
    user_id integer NOT NULL,
    employee_id integer NOT NULL,
    username character varying(50) NOT NULL,
    password_hash text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp without time zone DEFAULT now() NOT NULL
);


--
-- Name: app_user_user_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.app_user ALTER COLUMN user_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.app_user_user_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: audit_log; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.audit_log (
    audit_id bigint NOT NULL,
    table_name text NOT NULL,
    record_id bigint,
    action text NOT NULL,
    old_data jsonb,
    new_data jsonb,
    changed_by integer,
    changed_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT audit_log_action_check CHECK ((action = ANY (ARRAY['INSERT'::text, 'UPDATE'::text, 'DELETE'::text])))
);


--
-- Name: audit_log_audit_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.audit_log_audit_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: audit_log_audit_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.audit_log_audit_id_seq OWNED BY public.audit_log.audit_id;


--
-- Name: cap_purchase; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cap_purchase (
    purchase_id integer NOT NULL,
    vendor_id integer NOT NULL,
    purchase_date date NOT NULL,
    qty integer NOT NULL,
    unit_cost numeric(10,2) NOT NULL,
    CONSTRAINT cap_purchase_qty_check CHECK ((qty > 0)),
    CONSTRAINT cap_purchase_unit_cost_check CHECK ((unit_cost >= (0)::numeric)),
    CONSTRAINT ck_cap_qty CHECK ((qty > 0)),
    CONSTRAINT ck_cap_unit_cost CHECK ((unit_cost >= (0)::numeric))
);


--
-- Name: cap_purchase_purchase_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.cap_purchase ALTER COLUMN purchase_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.cap_purchase_purchase_id_seq
    START WITH 0
    INCREMENT BY 1
    MINVALUE 0
    NO MAXVALUE
    CACHE 1
);


--
-- Name: customer; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.customer (
    customer_id integer NOT NULL,
    name character varying(100) NOT NULL,
    phone character varying(20),
    address character varying(255),
    region_id integer NOT NULL,
    standing_qty integer DEFAULT 0 NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    CONSTRAINT ck_customer_standing CHECK ((standing_qty >= 0)),
    CONSTRAINT customer_standing_qty_check CHECK ((standing_qty >= 0))
);


--
-- Name: customer_customer_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.customer ALTER COLUMN customer_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.customer_customer_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: delivery; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.delivery (
    delivery_id integer NOT NULL,
    run_id integer NOT NULL,
    customer_id integer NOT NULL,
    delivered_qty integer NOT NULL,
    empties_returned integer DEFAULT 0 NOT NULL,
    unit_price numeric(10,2) NOT NULL,
    entered_by integer NOT NULL,
    entered_at timestamp without time zone DEFAULT now() NOT NULL,
    CONSTRAINT ck_delivered_qty CHECK ((delivered_qty >= 0)),
    CONSTRAINT ck_delivery_price CHECK ((unit_price > (0)::numeric)),
    CONSTRAINT ck_empties_returned CHECK ((empties_returned >= 0)),
    CONSTRAINT delivery_delivered_qty_check CHECK ((delivered_qty >= 0)),
    CONSTRAINT delivery_empties_returned_check CHECK ((empties_returned >= 0)),
    CONSTRAINT delivery_unit_price_check CHECK ((unit_price >= (0)::numeric))
);


--
-- Name: delivery_delivery_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.delivery ALTER COLUMN delivery_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.delivery_delivery_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: employee; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.employee (
    employee_id integer NOT NULL,
    name character varying(100) NOT NULL,
    salary integer DEFAULT 0 NOT NULL,
    username text,
    password_hash text,
    CONSTRAINT ck_employee_salary CHECK ((salary >= 0))
);


--
-- Name: employee_employee_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.employee ALTER COLUMN employee_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.employee_employee_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: employee_role; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.employee_role (
    employee_id integer NOT NULL,
    role_id integer NOT NULL
);


--
-- Name: payment; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment (
    payment_id integer NOT NULL,
    customer_id integer NOT NULL,
    amount numeric(10,2) NOT NULL,
    method public.payment_method NOT NULL,
    paid_at timestamp without time zone DEFAULT now() NOT NULL,
    entered_by integer NOT NULL,
    CONSTRAINT ck_payment_amount CHECK ((amount > (0)::numeric)),
    CONSTRAINT payment_amount_check CHECK ((amount > (0)::numeric))
);


--
-- Name: payment_payment_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.payment ALTER COLUMN payment_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.payment_payment_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: production_batch; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.production_batch (
    batch_id integer NOT NULL,
    batch_date date NOT NULL,
    bottles_filled integer NOT NULL,
    caps_used integer NOT NULL,
    entered_by integer NOT NULL,
    CONSTRAINT ck_batch_bottles CHECK ((bottles_filled > 0)),
    CONSTRAINT ck_batch_caps CHECK ((caps_used >= 0)),
    CONSTRAINT production_batch_bottles_filled_check CHECK ((bottles_filled >= 0)),
    CONSTRAINT production_batch_caps_used_check CHECK ((caps_used >= 0))
);


--
-- Name: production_batch_batch_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.production_batch ALTER COLUMN batch_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.production_batch_batch_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: region; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.region (
    region_id integer NOT NULL,
    name character varying(100) NOT NULL
);


--
-- Name: region_price; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.region_price (
    price_id integer NOT NULL,
    region_id integer NOT NULL,
    price_per_bottle numeric(10,2) NOT NULL,
    effective_from date NOT NULL,
    CONSTRAINT ck_price_positive CHECK ((price_per_bottle > (0)::numeric)),
    CONSTRAINT region_price_price_per_bottle_check CHECK ((price_per_bottle >= (0)::numeric))
);


--
-- Name: region_price_price_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.region_price ALTER COLUMN price_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.region_price_price_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: region_region_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.region ALTER COLUMN region_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.region_region_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: region_schedule; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.region_schedule (
    schedule_id integer NOT NULL,
    region_id integer NOT NULL,
    interval_days integer NOT NULL,
    effective_from date NOT NULL,
    CONSTRAINT ck_interval_positive CHECK ((interval_days > 0)),
    CONSTRAINT region_schedule_interval_days_check CHECK ((interval_days > 0))
);


--
-- Name: region_schedule_schedule_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.region_schedule ALTER COLUMN schedule_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.region_schedule_schedule_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: role; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.role (
    role_id integer NOT NULL,
    role_name character varying(50) NOT NULL
);


--
-- Name: supply_run; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.supply_run (
    run_id integer NOT NULL,
    run_date date NOT NULL,
    driver_id integer NOT NULL
);


--
-- Name: supply_run_region; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.supply_run_region (
    run_id integer NOT NULL,
    region_id integer NOT NULL
);


--
-- Name: supply_run_run_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.supply_run ALTER COLUMN run_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.supply_run_run_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: v_cap_stock; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_cap_stock AS
 SELECT ( SELECT COALESCE(sum(cap_purchase.qty), (0)::bigint) AS "coalesce"
           FROM public.cap_purchase) AS caps_purchased,
    ( SELECT COALESCE(sum(production_batch.caps_used), (0)::bigint) AS "coalesce"
           FROM public.production_batch) AS caps_used,
    (( SELECT COALESCE(sum(cap_purchase.qty), (0)::bigint) AS "coalesce"
           FROM public.cap_purchase) - ( SELECT COALESCE(sum(production_batch.caps_used), (0)::bigint) AS "coalesce"
           FROM public.production_batch)) AS caps_remaining;


--
-- Name: v_customer_balance; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_customer_balance AS
 WITH billed AS (
         SELECT delivery.customer_id,
            sum(((delivery.delivered_qty)::numeric * delivery.unit_price)) AS total_billed
           FROM public.delivery
          GROUP BY delivery.customer_id
        ), paid AS (
         SELECT payment.customer_id,
            sum(payment.amount) AS total_paid
           FROM public.payment
          GROUP BY payment.customer_id
        )
 SELECT c.customer_id,
    c.name AS customer_name,
    r.name AS region_name,
    c.is_active,
    COALESCE(b.total_billed, (0)::numeric) AS total_billed,
    COALESCE(p.total_paid, (0)::numeric) AS total_paid,
    (COALESCE(b.total_billed, (0)::numeric) - COALESCE(p.total_paid, (0)::numeric)) AS outstanding_balance
   FROM (((public.customer c
     JOIN public.region r ON ((r.region_id = c.region_id)))
     LEFT JOIN billed b ON ((b.customer_id = c.customer_id)))
     LEFT JOIN paid p ON ((p.customer_id = c.customer_id)));


--
-- Name: v_customer_balance_aging; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_customer_balance_aging AS
 WITH bills AS (
         SELECT d.customer_id,
            sr.run_date,
            sum(((d.delivered_qty)::numeric * d.unit_price)) AS amount
           FROM (public.delivery d
             JOIN public.supply_run sr ON ((sr.run_id = d.run_id)))
          GROUP BY d.customer_id, sr.run_date
        ), paid AS (
         SELECT payment.customer_id,
            sum(payment.amount) AS total_paid
           FROM public.payment
          GROUP BY payment.customer_id
        ), running AS (
         SELECT bills.customer_id,
            bills.run_date,
            bills.amount,
            sum(bills.amount) OVER (PARTITION BY bills.customer_id ORDER BY bills.run_date ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS cum_billed
           FROM bills
        ), open_items AS (
         SELECT r.customer_id,
            r.run_date,
            GREATEST((0)::numeric, LEAST(r.amount, (r.cum_billed - COALESCE(p.total_paid, (0)::numeric)))) AS unpaid
           FROM (running r
             LEFT JOIN paid p ON ((p.customer_id = r.customer_id)))
        )
 SELECT c.customer_id,
    c.name AS customer_name,
    rg.name AS region_name,
    c.is_active,
    COALESCE(sum(o.unpaid) FILTER (WHERE ((CURRENT_DATE - o.run_date) <= 30)), (0)::numeric) AS days_0_30,
    COALESCE(sum(o.unpaid) FILTER (WHERE (((CURRENT_DATE - o.run_date) >= 31) AND ((CURRENT_DATE - o.run_date) <= 60))), (0)::numeric) AS days_31_60,
    COALESCE(sum(o.unpaid) FILTER (WHERE ((CURRENT_DATE - o.run_date) > 60)), (0)::numeric) AS days_61_plus,
    COALESCE(sum(o.unpaid), (0)::numeric) AS total_outstanding,
    min(o.run_date) FILTER (WHERE (o.unpaid > (0)::numeric)) AS oldest_unpaid_date
   FROM ((public.customer c
     JOIN public.region rg ON ((rg.region_id = c.region_id)))
     LEFT JOIN open_items o ON ((o.customer_id = c.customer_id)))
  GROUP BY c.customer_id, c.name, rg.name, c.is_active;


--
-- Name: v_customer_bottles_held; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_customer_bottles_held AS
 WITH moved AS (
         SELECT delivery.customer_id,
            sum(delivery.delivered_qty) AS total_delivered,
            sum(delivery.empties_returned) AS total_returned
           FROM public.delivery
          GROUP BY delivery.customer_id
        )
 SELECT c.customer_id,
    c.name AS customer_name,
    r.name AS region_name,
    c.is_active,
    COALESCE(m.total_delivered, (0)::bigint) AS total_delivered,
    COALESCE(m.total_returned, (0)::bigint) AS total_returned,
    (COALESCE(m.total_delivered, (0)::bigint) - COALESCE(m.total_returned, (0)::bigint)) AS bottles_held
   FROM ((public.customer c
     JOIN public.region r ON ((r.region_id = c.region_id)))
     LEFT JOIN moved m ON ((m.customer_id = c.customer_id)));


--
-- Name: v_filled_vs_delivered; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_filled_vs_delivered AS
 SELECT ( SELECT COALESCE(sum(production_batch.bottles_filled), (0)::bigint) AS "coalesce"
           FROM public.production_batch) AS bottles_filled,
    ( SELECT COALESCE(sum(delivery.delivered_qty), (0)::bigint) AS "coalesce"
           FROM public.delivery) AS bottles_delivered;


--
-- Name: v_payments_monthly_by_method; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_payments_monthly_by_method AS
 SELECT (date_trunc('month'::text, paid_at))::date AS month,
    method,
    count(*) AS payment_count,
    sum(amount) AS total_amount
   FROM public.payment
  GROUP BY (date_trunc('month'::text, paid_at)), method;


--
-- Name: v_production_monthly; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_production_monthly AS
 SELECT (date_trunc('month'::text, (batch_date)::timestamp with time zone))::date AS month,
    count(*) AS batches,
    sum(bottles_filled) AS bottles_filled,
    sum(caps_used) AS caps_used
   FROM public.production_batch
  GROUP BY (date_trunc('month'::text, (batch_date)::timestamp with time zone));


--
-- Name: v_sales_daily_by_region; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_sales_daily_by_region AS
 SELECT sr.run_date,
    r.region_id,
    r.name AS region_name,
    count(DISTINCT d.customer_id) AS customers_served,
    sum(d.delivered_qty) AS bottles_delivered,
    sum(d.empties_returned) AS empties_returned,
    sum(((d.delivered_qty)::numeric * d.unit_price)) AS revenue
   FROM (((public.delivery d
     JOIN public.supply_run sr ON ((sr.run_id = d.run_id)))
     JOIN public.customer c ON ((c.customer_id = d.customer_id)))
     JOIN public.region r ON ((r.region_id = c.region_id)))
  GROUP BY sr.run_date, r.region_id, r.name;


--
-- Name: v_sales_monthly_by_region; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_sales_monthly_by_region AS
 SELECT (date_trunc('month'::text, (sr.run_date)::timestamp with time zone))::date AS month,
    r.region_id,
    r.name AS region_name,
    count(DISTINCT d.customer_id) AS customers_served,
    sum(d.delivered_qty) AS bottles_delivered,
    sum(d.empties_returned) AS empties_returned,
    (sum(d.delivered_qty) - sum(d.empties_returned)) AS net_bottles_out,
    sum(((d.delivered_qty)::numeric * d.unit_price)) AS revenue
   FROM (((public.delivery d
     JOIN public.supply_run sr ON ((sr.run_id = d.run_id)))
     JOIN public.customer c ON ((c.customer_id = d.customer_id)))
     JOIN public.region r ON ((r.region_id = c.region_id)))
  GROUP BY (date_trunc('month'::text, (sr.run_date)::timestamp with time zone)), r.region_id, r.name;


--
-- Name: vendor; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vendor (
    vendor_id integer NOT NULL,
    name character varying(100) NOT NULL,
    phone character varying(20)
);


--
-- Name: vendor_vendor_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.vendor ALTER COLUMN vendor_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.vendor_vendor_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: audit_log audit_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_log ALTER COLUMN audit_id SET DEFAULT nextval('public.audit_log_audit_id_seq'::regclass);


--
-- Data for Name: app_user; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.app_user (user_id, employee_id, username, password_hash, is_active, created_at) FROM stdin;
\.


--
-- Data for Name: audit_log; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.audit_log (audit_id, table_name, record_id, action, old_data, new_data, changed_by, changed_at) FROM stdin;
1	payment	507	INSERT	\N	{"amount": 5000.00, "method": "online", "paid_at": "2026-12-19T14:25:17.779726", "entered_by": 6, "payment_id": 507, "customer_id": 19}	6	2026-12-19 14:25:17.779726+05
2	delivery	1805	UPDATE	{"run_id": 110, "entered_at": "2026-12-13T11:55:05.36203", "entered_by": 3, "unit_price": 55.00, "customer_id": 29, "delivery_id": 1805, "delivered_qty": 10, "empties_returned": 9}	{"run_id": 110, "entered_at": "2026-12-13T11:55:05.36203", "entered_by": 3, "unit_price": 55.00, "customer_id": 29, "delivery_id": 1805, "delivered_qty": 90, "empties_returned": 9}	6	2026-12-22 14:23:09.759163+05
3	delivery	1805	DELETE	{"run_id": 110, "entered_at": "2026-12-13T11:55:05.36203", "entered_by": 3, "unit_price": 55.00, "customer_id": 29, "delivery_id": 1805, "delivered_qty": 90, "empties_returned": 9}	\N	6	2026-12-22 14:23:28.748577+05
\.


--
-- Data for Name: cap_purchase; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.cap_purchase (purchase_id, vendor_id, purchase_date, qty, unit_cost) FROM stdin;
1	2	2026-08-13	2907	2.19
2	1	2026-09-12	4266	2.00
3	1	2026-09-16	4351	1.98
4	1	2026-09-22	3641	2.34
0	1	2026-07-20	5500	2.25
5	1	2026-12-13	80	2.05
6	1	2026-12-19	50	2.40
\.


--
-- Data for Name: customer; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.customer (customer_id, name, phone, address, region_id, standing_qty, is_active) FROM stdin;
1	Danish Qureshi	0300-5614226	House 16, Lane 12, Block B, GEHS	1	3	t
2	Tania Ansari	0355-8078673	House 3, Street 4, Block A, GEHS	1	3	t
3	Uzma Shaikh	0345-8038374	House 15, Sector 5, Block E, GEHS	1	6	f
4	Parvez Malik	0334-6708456	House 18, Lane 13, Block B, GEHS	1	3	t
5	Kashif Chaudhry	0333-5437923	House 3, Road 9, Block D, GEHS	1	3	t
6	Junaid Sheikh	0322-7067228	House 37, Lane 1, Block A, GEHS	1	5	t
7	Junaid Farooqi	0311-7377459	House 18, Sector 3, Block C, GEHS	1	3	t
8	Yasir Ansari	0355-3871230	House 35, Road 3, Block B, GEHS	1	4	t
9	Asadullah Sheikh	0321-6440561	House 4, Lane 13, Block A, GEHS	1	3	t
10	Saad Warsi	0333-4567281	House 32, Sector 3, Block D, GEHS	1	3	t
11	Uzma Sheikh	0322-8187926	House 38, Sector 4, Block C, GEHS	1	10	t
12	Qurat Ansari	0300-2839607	House 10, Road 13, Block B, GEHS	1	5	t
13	Iqra Soomro	0355-8852574	House 34, Block 14, Block E, GEHS	1	8	t
14	Luqman Sheikh	0322-6707197	House 8, Block 3, Block D, GEHS	1	4	t
15	Vaqar Abbasi	0345-3997281	House 33, Street 14, Block C, GEHS	1	5	t
16	Noman Chaudhry	0312-9897858	House 1, Phase 8, Block C, GEHS	1	2	t
17	Vaqar Rizvi	0321-1971823	House 16, Phase 2, Block A, GEHS	1	5	t
18	Mudassar Sheikh	0312-3154051	House 31, Phase 5, Block B, GEHS	1	4	t
19	Saad Sheikh	0321-6229731	House 26, Road 8, Block C, GEHS	1	6	t
20	Usman Farooqi	0311-6672134	House 2, Phase 4, Block E, GEHS	1	5	f
21	Ibrahim Siddiqui	0321-2130789	House 3, Block 9, Block A, GEHS	1	3	t
22	Moiz Warsi	0355-8930103	House 16, Sector 4, Block D, GEHS	1	2	t
23	Farah Memon	0334-8835373	House 4, Road 1, Block A, Satellite Town	2	4	t
24	Umair Qureshi	0321-4214348	House 13, Phase 3, Block D, Satellite Town	2	4	t
25	Usman Ansari	0340-2642635	House 4, Road 14, Block E, Satellite Town	2	2	t
26	Mudassar Farooqi	0312-7818496	House 32, Sector 14, Block B, Satellite Town	2	4	t
27	Iqra Khan	0334-5449368	House 30, Block 12, Block D, Satellite Town	2	8	t
28	Uzma Iqbal	0312-4185957	House 19, Lane 10, Block A, Satellite Town	2	5	t
29	Ayesha Siddiqui	0300-8999183	House 33, Phase 1, Block B, Satellite Town	2	10	t
30	Qasim Ansari	0355-2140194	House 16, Sector 15, Block A, Satellite Town	2	5	t
31	Faisal Zaidi	0311-8033426	House 38, Phase 6, Block E, Satellite Town	2	8	t
32	Ibrahim Hashmi	0321-5456272	House 26, Lane 8, Block C, Satellite Town	2	3	t
33	Imran Khan	0340-2677407	House 5, Phase 9, Block B, Satellite Town	2	3	t
34	Vaqar Ansari	0321-7199635	House 19, Lane 14, Block D, Satellite Town	2	4	t
35	Parvez Latif	0300-6022741	House 7, Lane 2, Block C, Satellite Town	2	6	t
36	Noman Abbasi	0322-4533779	House 22, Lane 9, Block C, Satellite Town	2	4	t
37	Talha Siddiqui	0311-8106422	House 18, Street 6, Block A, Satellite Town	2	5	t
38	Waleed Malik	0340-8175395	House 36, Street 2, Block A, Satellite Town	2	8	t
39	Noman Sheikh	0300-7194416	House 38, Phase 7, Block B, Satellite Town	2	3	t
40	Waseem Siddiqui	0333-4524499	House 16, Road 6, Block A, Satellite Town	2	5	t
41	Kiran Zaidi	0312-4971793	House 11, Lane 1, Block D, Satellite Town	2	3	t
42	Owais Memon	0321-5476257	House 11, Road 7, Block A, Satellite Town	2	6	t
43	Tariq Shaikh	0340-6866294	House 20, Lane 1, Block B, Star Villas	3	5	t
44	Naveed Abbasi	0333-9546409	House 26, Road 6, Block E, Star Villas	3	8	t
45	Yusra Abbasi	0300-2818692	House 39, Sector 12, Block C, Star Villas	3	5	t
46	Rabia Qureshi	0334-4188992	House 17, Street 1, Block D, Star Villas	3	4	t
47	Ghazanfar Shaikh	0333-8235969	House 5, Road 10, Block C, Star Villas	3	3	t
48	Jawad Rizvi	0345-6188935	House 27, Block 12, Block D, Star Villas	3	3	t
49	Kiran Soomro	0312-6049101	House 26, Phase 5, Block A, Star Villas	3	3	t
50	Yusra Zaidi	0333-8801207	House 29, Sector 9, Block B, Star Villas	3	4	t
51	Owais Malik	0311-5761145	House 33, Road 6, Block E, Star Villas	3	2	t
52	Usman Rizvi	0321-4340845	House 10, Street 4, Block A, Star Villas	3	10	t
53	Naveed Ansari	0340-7953166	House 37, Lane 8, Block D, Star Villas	3	3	t
54	Haris Khan	0311-8132769	House 15, Lane 8, Block E, Star Villas	3	2	t
55	Talha Qureshi	0340-3237058	House 30, Road 9, Block E, Star Villas	3	5	t
56	Waseem Raza	0355-9468772	House 28, Phase 15, Block D, Star Villas	3	3	t
57	Mahnoor Abbasi	0321-5652512	House 34, Sector 5, Block B, Star Villas	3	4	t
58	Usman Abbasi	0333-6363836	House 35, Street 3, Block B, Star Villas	3	3	t
59	Ibrahim Shaikh	0311-7960328	House 27, Block 8, Block E, Star Villas	3	4	t
60	Waseem Warsi	0300-7381734	House 31, Street 5, Block C, Star Villas	3	5	t
61	Ashar Waseem	03001002003	House 2221	1	4	f
62	Sarmad waseem	06777788976	house12334	2	2	t
\.


--
-- Data for Name: delivery; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.delivery (delivery_id, run_id, customer_id, delivered_qty, empties_returned, unit_price, entered_by, entered_at) FROM stdin;
1	1	1	4	3	60.00	2	2026-07-24 14:15:00
2	1	2	4	2	60.00	2	2026-07-24 20:39:00
3	1	4	2	1	60.00	2	2026-07-24 16:55:00
4	1	5	4	2	60.00	2	2026-07-24 14:39:00
5	1	6	5	3	60.00	2	2026-07-24 15:16:00
6	1	7	3	1	60.00	2	2026-07-24 14:10:00
7	1	8	5	4	60.00	2	2026-07-24 16:02:00
8	1	9	2	2	60.00	2	2026-07-24 19:14:00
9	1	10	4	2	60.00	2	2026-07-24 20:59:00
10	1	11	10	8	60.00	2	2026-07-24 15:58:00
11	1	12	5	5	60.00	2	2026-07-24 20:19:00
12	1	13	8	7	60.00	2	2026-07-24 14:29:00
13	1	14	4	2	60.00	2	2026-07-24 18:31:00
14	1	15	4	2	60.00	2	2026-07-24 16:38:00
15	1	16	3	1	60.00	2	2026-07-24 14:48:00
16	1	17	5	5	60.00	2	2026-07-24 17:33:00
17	1	19	7	6	60.00	2	2026-07-24 19:52:00
18	1	21	3	2	60.00	2	2026-07-24 16:20:00
19	2	1	3	4	60.00	2	2026-07-25 18:00:00
20	2	2	3	4	60.00	2	2026-07-25 17:07:00
21	2	4	3	2	60.00	2	2026-07-25 18:45:00
22	2	5	2	4	60.00	2	2026-07-25 15:29:00
23	2	6	6	5	60.00	2	2026-07-25 18:47:00
24	2	8	3	5	60.00	2	2026-07-25 16:59:00
25	2	9	3	2	60.00	2	2026-07-25 16:46:00
26	2	10	2	4	60.00	2	2026-07-25 20:09:00
27	2	11	10	10	60.00	2	2026-07-25 18:48:00
28	2	12	5	5	60.00	2	2026-07-25 20:12:00
29	2	13	7	8	60.00	2	2026-07-25 15:54:00
30	2	14	3	4	60.00	2	2026-07-25 19:58:00
31	2	15	5	4	60.00	2	2026-07-25 17:02:00
32	2	17	5	5	60.00	2	2026-07-25 20:54:00
33	2	18	3	3	60.00	2	2026-07-25 19:09:00
34	2	19	6	7	60.00	2	2026-07-25 14:30:00
35	2	21	4	3	60.00	2	2026-07-25 19:25:00
36	3	1	3	3	60.00	2	2026-07-26 18:19:00
37	3	2	3	3	60.00	2	2026-07-26 17:54:00
38	3	6	4	6	60.00	2	2026-07-26 18:22:00
39	3	8	3	3	60.00	2	2026-07-26 16:00:00
40	3	9	3	3	60.00	2	2026-07-26 18:47:00
41	3	11	10	10	60.00	2	2026-07-26 18:51:00
42	3	12	6	5	60.00	2	2026-07-26 16:43:00
43	3	13	8	7	60.00	2	2026-07-26 19:06:00
44	3	14	4	3	60.00	2	2026-07-26 20:28:00
45	3	15	5	5	60.00	2	2026-07-26 14:58:00
46	3	16	2	3	60.00	2	2026-07-26 15:08:00
47	3	18	5	3	60.00	2	2026-07-26 16:53:00
48	4	1	2	3	60.00	3	2026-07-27 18:26:00
49	4	2	3	3	60.00	3	2026-07-27 15:28:00
50	4	4	3	3	60.00	3	2026-07-27 14:43:00
51	4	6	5	4	60.00	3	2026-07-27 17:17:00
52	4	7	2	3	60.00	3	2026-07-27 14:42:00
53	4	8	4	3	60.00	3	2026-07-27 14:50:00
54	4	10	3	2	60.00	3	2026-07-27 14:53:00
55	4	11	10	10	60.00	3	2026-07-27 20:55:00
56	4	12	6	6	60.00	3	2026-07-27 14:17:00
57	4	13	8	8	60.00	3	2026-07-27 18:16:00
58	4	14	4	4	60.00	3	2026-07-27 15:00:00
59	4	15	6	5	60.00	3	2026-07-27 16:01:00
60	4	16	1	2	60.00	3	2026-07-27 18:07:00
61	4	17	5	5	60.00	3	2026-07-27 18:37:00
62	4	18	5	5	60.00	3	2026-07-27 14:46:00
63	4	21	2	4	60.00	3	2026-07-27 19:01:00
64	4	22	1	0	60.00	3	2026-07-27 19:06:00
65	5	1	3	2	60.00	3	2026-07-28 14:27:00
66	5	2	3	3	60.00	3	2026-07-28 18:03:00
67	5	4	3	3	60.00	3	2026-07-28 19:07:00
68	5	7	3	2	60.00	3	2026-07-28 16:38:00
69	5	8	5	4	60.00	3	2026-07-28 15:09:00
70	5	9	3	3	60.00	3	2026-07-28 16:54:00
71	5	10	3	3	60.00	3	2026-07-28 18:14:00
72	5	11	11	10	60.00	3	2026-07-28 18:43:00
73	5	12	5	6	60.00	3	2026-07-28 14:11:00
74	5	13	8	8	60.00	3	2026-07-28 16:00:00
75	5	14	3	4	60.00	3	2026-07-28 14:09:00
76	5	16	3	1	60.00	3	2026-07-28 15:24:00
77	5	17	5	5	60.00	3	2026-07-28 16:46:00
78	5	19	6	6	60.00	3	2026-07-28 15:10:00
79	5	21	3	2	60.00	3	2026-07-28 16:28:00
80	5	22	1	1	60.00	3	2026-07-28 17:17:00
81	6	1	3	3	60.00	3	2026-07-29 14:32:00
82	6	2	3	3	60.00	3	2026-07-29 20:22:00
83	6	5	3	2	60.00	3	2026-07-29 15:06:00
84	6	6	6	5	60.00	3	2026-07-29 15:48:00
85	6	7	2	3	60.00	3	2026-07-29 17:48:00
86	6	8	5	5	60.00	3	2026-07-29 19:40:00
87	6	9	3	3	60.00	3	2026-07-29 15:28:00
88	6	10	3	3	60.00	3	2026-07-29 20:17:00
89	6	11	10	11	60.00	3	2026-07-29 16:29:00
90	6	12	5	5	60.00	3	2026-07-29 14:41:00
91	6	14	5	3	60.00	3	2026-07-29 17:29:00
92	6	16	2	3	60.00	3	2026-07-29 17:58:00
93	6	17	5	5	60.00	3	2026-07-29 18:30:00
94	6	19	6	6	60.00	3	2026-07-29 19:05:00
95	6	21	3	3	60.00	3	2026-07-29 19:28:00
96	6	22	3	1	60.00	3	2026-07-29 15:23:00
97	7	1	2	3	60.00	2	2026-07-30 18:23:00
98	7	2	3	3	60.00	2	2026-07-30 16:49:00
99	7	4	3	3	60.00	2	2026-07-30 15:04:00
100	7	5	4	3	60.00	2	2026-07-30 20:34:00
101	7	7	3	2	60.00	2	2026-07-30 20:39:00
102	7	8	4	5	60.00	2	2026-07-30 15:53:00
103	7	9	3	3	60.00	2	2026-07-30 19:28:00
104	7	10	3	3	60.00	2	2026-07-30 17:39:00
105	7	11	9	10	60.00	2	2026-07-30 15:34:00
106	7	13	8	8	60.00	2	2026-07-30 16:43:00
107	7	15	5	6	60.00	2	2026-07-30 20:24:00
108	7	16	2	2	60.00	2	2026-07-30 20:12:00
109	7	17	5	5	60.00	2	2026-07-30 14:41:00
110	7	18	4	5	60.00	2	2026-07-30 19:54:00
111	7	19	6	6	60.00	2	2026-07-30 20:10:00
112	7	22	1	3	60.00	2	2026-07-30 14:58:00
113	8	1	3	2	60.00	3	2026-07-31 18:21:00
114	8	2	2	3	60.00	3	2026-07-31 19:30:00
115	8	4	3	3	60.00	3	2026-07-31 19:49:00
116	8	5	3	4	60.00	3	2026-07-31 14:50:00
117	8	6	5	6	60.00	3	2026-07-31 18:25:00
118	8	7	3	3	60.00	3	2026-07-31 14:48:00
119	8	8	4	4	60.00	3	2026-07-31 20:41:00
120	8	9	3	3	60.00	3	2026-07-31 17:56:00
121	8	10	2	3	60.00	3	2026-07-31 16:11:00
122	8	11	11	9	60.00	3	2026-07-31 16:51:00
123	8	12	4	5	60.00	3	2026-07-31 18:52:00
124	8	13	8	8	60.00	3	2026-07-31 14:20:00
125	8	14	5	5	60.00	3	2026-07-31 19:27:00
126	8	15	4	5	60.00	3	2026-07-31 14:46:00
127	8	16	1	2	60.00	3	2026-07-31 16:40:00
128	8	18	3	4	60.00	3	2026-07-31 16:32:00
129	8	19	6	6	60.00	3	2026-07-31 15:54:00
130	8	21	3	3	60.00	3	2026-07-31 15:04:00
131	8	22	2	1	60.00	3	2026-07-31 17:36:00
132	9	2	3	2	60.00	2	2026-08-01 20:31:00
133	9	4	3	3	60.00	2	2026-08-01 17:51:00
134	9	5	3	3	60.00	2	2026-08-01 14:19:00
135	9	6	4	5	60.00	2	2026-08-01 18:26:00
136	9	7	3	3	60.00	2	2026-08-01 15:20:00
137	9	8	5	4	60.00	2	2026-08-01 16:08:00
138	9	9	4	3	60.00	2	2026-08-01 15:49:00
139	9	10	3	2	60.00	2	2026-08-01 20:07:00
140	9	11	10	11	60.00	2	2026-08-01 16:59:00
141	9	12	6	4	60.00	2	2026-08-01 16:54:00
142	9	13	9	8	60.00	2	2026-08-01 16:08:00
143	9	14	4	5	60.00	2	2026-08-01 18:41:00
144	9	16	3	1	60.00	2	2026-08-01 19:57:00
145	9	17	6	5	60.00	2	2026-08-01 14:52:00
146	9	18	5	3	60.00	2	2026-08-01 16:41:00
147	9	19	7	6	60.00	2	2026-08-01 19:01:00
148	9	21	3	3	60.00	2	2026-08-01 19:19:00
149	9	22	1	2	60.00	2	2026-08-01 16:29:00
150	10	1	3	3	60.00	3	2026-08-02 19:23:00
151	10	2	2	3	60.00	3	2026-08-02 14:36:00
152	10	4	3	3	60.00	3	2026-08-02 14:24:00
153	10	5	3	3	60.00	3	2026-08-02 20:39:00
154	10	6	5	4	60.00	3	2026-08-02 17:23:00
155	10	7	3	3	60.00	3	2026-08-02 20:09:00
156	10	8	5	5	60.00	3	2026-08-02 14:02:00
157	10	9	2	4	60.00	3	2026-08-02 18:29:00
158	10	11	11	10	60.00	3	2026-08-02 16:10:00
159	10	12	5	6	60.00	3	2026-08-02 18:21:00
160	10	13	7	9	60.00	3	2026-08-02 19:36:00
161	10	14	4	4	60.00	3	2026-08-02 16:43:00
162	10	15	5	4	60.00	3	2026-08-02 20:57:00
163	10	16	2	3	60.00	3	2026-08-02 18:30:00
164	10	17	6	6	60.00	3	2026-08-02 18:14:00
165	10	18	4	5	60.00	3	2026-08-02 18:40:00
166	10	19	5	7	60.00	3	2026-08-02 15:52:00
167	10	21	3	3	60.00	3	2026-08-02 15:01:00
168	10	22	1	1	60.00	3	2026-08-02 19:13:00
169	11	2	3	2	60.00	3	2026-08-03 14:18:00
170	11	4	2	3	60.00	3	2026-08-03 19:16:00
171	11	5	4	3	60.00	3	2026-08-03 16:59:00
172	11	6	5	5	60.00	3	2026-08-03 18:47:00
173	11	7	4	3	60.00	3	2026-08-03 15:40:00
174	11	8	4	5	60.00	3	2026-08-03 19:30:00
175	11	9	3	2	60.00	3	2026-08-03 18:59:00
176	11	10	2	3	60.00	3	2026-08-03 17:41:00
177	11	12	5	5	60.00	3	2026-08-03 20:05:00
178	11	13	8	7	60.00	3	2026-08-03 15:26:00
179	11	14	4	4	60.00	3	2026-08-03 20:25:00
180	11	15	5	5	60.00	3	2026-08-03 14:00:00
181	11	16	2	2	60.00	3	2026-08-03 16:29:00
182	11	17	4	6	60.00	3	2026-08-03 15:54:00
183	11	18	4	4	60.00	3	2026-08-03 16:10:00
184	11	19	6	5	60.00	3	2026-08-03 14:47:00
185	11	21	3	3	60.00	3	2026-08-03 15:39:00
186	12	1	4	3	60.00	2	2026-08-04 19:23:00
187	12	2	3	3	60.00	2	2026-08-04 20:35:00
188	12	4	4	2	60.00	2	2026-08-04 15:10:00
189	12	5	3	4	60.00	2	2026-08-04 19:13:00
190	12	6	6	5	60.00	2	2026-08-04 17:51:00
191	12	7	2	4	60.00	2	2026-08-04 17:36:00
192	12	8	4	4	60.00	2	2026-08-04 19:01:00
193	12	9	3	3	60.00	2	2026-08-04 18:04:00
194	12	10	3	2	60.00	2	2026-08-04 18:03:00
195	12	11	9	11	60.00	2	2026-08-04 14:18:00
196	12	12	4	5	60.00	2	2026-08-04 16:57:00
197	12	15	6	5	60.00	2	2026-08-04 15:41:00
198	12	16	3	2	60.00	2	2026-08-04 17:33:00
199	12	18	4	4	60.00	2	2026-08-04 16:29:00
200	12	19	7	6	60.00	2	2026-08-04 17:52:00
201	12	21	3	3	60.00	2	2026-08-04 16:12:00
202	12	22	2	1	60.00	2	2026-08-04 14:51:00
203	13	2	3	3	60.00	3	2026-08-05 17:15:00
204	13	4	3	4	60.00	3	2026-08-05 17:54:00
205	13	5	3	3	60.00	3	2026-08-05 14:17:00
206	13	6	5	6	60.00	3	2026-08-05 20:04:00
207	13	7	4	2	60.00	3	2026-08-05 15:30:00
208	13	9	3	3	60.00	3	2026-08-05 15:59:00
209	13	10	2	3	60.00	3	2026-08-05 15:44:00
210	13	11	10	9	60.00	3	2026-08-05 18:20:00
211	13	12	6	4	60.00	3	2026-08-05 19:22:00
212	13	13	7	8	60.00	3	2026-08-05 17:06:00
213	13	14	4	4	60.00	3	2026-08-05 15:23:00
214	13	15	5	6	60.00	3	2026-08-05 19:09:00
215	13	16	3	3	60.00	3	2026-08-05 18:46:00
216	13	17	5	4	60.00	3	2026-08-05 15:24:00
217	13	18	5	4	60.00	3	2026-08-05 19:43:00
218	13	19	5	7	60.00	3	2026-08-05 19:41:00
219	13	21	3	3	60.00	3	2026-08-05 15:08:00
220	13	22	3	2	60.00	3	2026-08-05 19:03:00
221	14	1	2	4	60.00	3	2026-08-06 14:40:00
222	14	2	2	3	60.00	3	2026-08-06 20:27:00
223	14	4	3	3	60.00	3	2026-08-06 18:58:00
224	14	5	4	3	60.00	3	2026-08-06 17:17:00
225	14	6	5	5	60.00	3	2026-08-06 18:36:00
226	14	7	3	4	60.00	3	2026-08-06 14:13:00
227	14	8	3	4	60.00	3	2026-08-06 14:19:00
228	14	9	2	3	60.00	3	2026-08-06 19:57:00
229	14	10	3	2	60.00	3	2026-08-06 20:44:00
230	14	11	10	10	60.00	3	2026-08-06 14:06:00
231	14	12	5	6	60.00	3	2026-08-06 18:49:00
232	14	13	8	7	60.00	3	2026-08-06 14:40:00
233	14	15	5	5	60.00	3	2026-08-06 18:24:00
234	14	16	1	3	60.00	3	2026-08-06 14:49:00
235	14	17	5	5	60.00	3	2026-08-06 14:17:00
236	14	18	4	5	60.00	3	2026-08-06 19:24:00
237	14	19	6	5	60.00	3	2026-08-06 16:28:00
238	14	21	3	3	60.00	3	2026-08-06 14:11:00
239	14	22	3	3	60.00	3	2026-08-06 17:06:00
240	15	1	4	2	60.00	2	2026-08-07 19:12:00
241	15	2	2	2	60.00	2	2026-08-07 16:18:00
242	15	4	4	3	60.00	2	2026-08-07 20:15:00
243	15	5	2	4	60.00	2	2026-08-07 16:07:00
244	15	6	6	5	60.00	2	2026-08-07 15:43:00
245	15	7	2	3	60.00	2	2026-08-07 19:13:00
246	15	8	4	3	60.00	2	2026-08-07 20:54:00
247	15	9	2	2	60.00	2	2026-08-07 15:40:00
248	15	10	3	3	60.00	2	2026-08-07 19:27:00
249	15	11	11	10	60.00	2	2026-08-07 17:37:00
250	15	12	4	5	60.00	2	2026-08-07 18:02:00
251	15	13	9	8	60.00	2	2026-08-07 18:40:00
252	15	14	4	4	60.00	2	2026-08-07 19:42:00
253	15	15	5	5	60.00	2	2026-08-07 18:41:00
254	15	16	2	1	60.00	2	2026-08-07 20:27:00
255	15	17	5	5	60.00	2	2026-08-07 18:47:00
256	15	18	5	4	60.00	2	2026-08-07 15:28:00
257	15	19	7	6	60.00	2	2026-08-07 19:32:00
258	15	22	2	3	60.00	2	2026-08-07 17:58:00
259	16	1	3	4	60.00	3	2026-08-08 16:54:00
260	16	2	3	2	60.00	3	2026-08-08 18:37:00
261	16	4	3	4	60.00	3	2026-08-08 15:19:00
262	16	5	3	2	60.00	3	2026-08-08 18:24:00
263	16	6	4	6	60.00	3	2026-08-08 17:11:00
264	16	7	3	2	60.00	3	2026-08-08 18:10:00
265	16	8	4	4	60.00	3	2026-08-08 20:28:00
266	16	11	10	11	60.00	3	2026-08-08 20:24:00
267	16	12	4	4	60.00	3	2026-08-08 17:43:00
268	16	13	7	9	60.00	3	2026-08-08 17:10:00
269	16	14	4	4	60.00	3	2026-08-08 16:02:00
270	16	15	5	5	60.00	3	2026-08-08 20:29:00
271	16	16	1	2	60.00	3	2026-08-08 18:32:00
272	16	17	6	5	60.00	3	2026-08-08 20:23:00
273	16	18	3	5	60.00	3	2026-08-08 18:13:00
274	16	19	6	7	60.00	3	2026-08-08 16:55:00
275	16	21	3	3	60.00	3	2026-08-08 20:52:00
276	17	1	3	3	60.00	2	2026-08-09 19:59:00
277	17	2	2	3	60.00	2	2026-08-09 16:37:00
278	17	4	3	3	60.00	2	2026-08-09 19:29:00
279	17	5	3	3	60.00	2	2026-08-09 20:34:00
280	17	7	2	3	60.00	2	2026-08-09 16:20:00
281	17	8	5	4	60.00	2	2026-08-09 15:36:00
282	17	9	3	2	60.00	2	2026-08-09 14:06:00
283	17	10	3	3	60.00	2	2026-08-09 14:59:00
284	17	11	10	10	60.00	2	2026-08-09 17:12:00
285	17	14	4	4	60.00	2	2026-08-09 14:41:00
286	17	15	5	5	60.00	2	2026-08-09 14:25:00
287	17	16	2	1	60.00	2	2026-08-09 17:41:00
288	17	17	5	6	60.00	2	2026-08-09 17:04:00
289	17	18	3	3	60.00	2	2026-08-09 14:00:00
290	17	19	5	6	60.00	2	2026-08-09 19:08:00
291	17	21	3	3	60.00	2	2026-08-09 19:51:00
292	17	22	2	2	60.00	2	2026-08-09 15:24:00
293	18	4	4	3	60.00	2	2026-08-10 17:23:00
294	18	5	2	3	60.00	2	2026-08-10 20:04:00
295	18	6	5	4	60.00	2	2026-08-10 15:02:00
296	18	8	4	5	60.00	2	2026-08-10 19:45:00
297	18	9	2	3	60.00	2	2026-08-10 14:40:00
298	18	10	3	3	60.00	2	2026-08-10 14:19:00
299	18	13	8	7	60.00	2	2026-08-10 17:37:00
300	18	14	4	4	60.00	2	2026-08-10 16:44:00
301	18	16	2	2	60.00	2	2026-08-10 14:59:00
302	18	17	6	5	60.00	2	2026-08-10 14:19:00
303	18	18	4	3	60.00	2	2026-08-10 14:00:00
304	18	19	6	5	60.00	2	2026-08-10 17:22:00
305	18	21	3	3	60.00	2	2026-08-10 15:23:00
306	18	22	2	2	60.00	2	2026-08-10 19:56:00
307	19	1	4	3	60.00	2	2026-08-11 14:25:00
308	19	2	3	2	60.00	2	2026-08-11 20:54:00
309	19	4	2	4	60.00	2	2026-08-11 14:23:00
310	19	5	3	2	60.00	2	2026-08-11 19:39:00
311	19	6	4	5	60.00	2	2026-08-11 20:49:00
312	19	8	4	4	60.00	2	2026-08-11 15:00:00
313	19	9	4	2	60.00	2	2026-08-11 16:40:00
314	19	12	4	4	60.00	2	2026-08-11 20:47:00
315	19	13	9	8	60.00	2	2026-08-11 15:26:00
316	19	14	4	4	60.00	2	2026-08-11 19:17:00
317	19	17	5	6	60.00	2	2026-08-11 17:47:00
318	19	18	4	4	60.00	2	2026-08-11 19:52:00
319	19	19	6	6	60.00	2	2026-08-11 17:42:00
320	19	21	3	3	60.00	2	2026-08-11 20:20:00
321	19	22	2	2	60.00	2	2026-08-11 16:28:00
322	20	2	3	3	60.00	3	2026-08-12 15:57:00
323	20	4	3	2	60.00	3	2026-08-12 20:53:00
324	20	5	2	3	60.00	3	2026-08-12 14:10:00
325	20	6	4	4	60.00	3	2026-08-12 17:01:00
326	20	7	3	2	60.00	3	2026-08-12 15:58:00
327	20	8	4	4	60.00	3	2026-08-12 14:39:00
328	20	9	3	4	60.00	3	2026-08-12 17:26:00
329	20	10	3	3	60.00	3	2026-08-12 16:24:00
330	20	11	11	10	60.00	3	2026-08-12 15:40:00
331	20	12	5	4	60.00	3	2026-08-12 17:50:00
332	20	13	7	9	60.00	3	2026-08-12 16:58:00
333	20	14	4	4	60.00	3	2026-08-12 15:01:00
334	20	15	5	5	60.00	3	2026-08-12 14:51:00
335	20	16	3	2	60.00	3	2026-08-12 15:10:00
336	20	17	5	5	60.00	3	2026-08-12 18:52:00
337	20	18	4	4	60.00	3	2026-08-12 18:54:00
338	20	19	6	6	60.00	3	2026-08-12 15:15:00
339	20	21	3	3	60.00	3	2026-08-12 18:01:00
340	20	22	3	2	60.00	3	2026-08-12 18:09:00
341	21	1	3	4	60.00	3	2026-08-13 19:36:00
342	21	5	4	2	60.00	3	2026-08-13 16:58:00
343	21	6	6	4	60.00	3	2026-08-13 14:59:00
344	21	7	3	3	60.00	3	2026-08-13 15:22:00
345	21	8	4	4	60.00	3	2026-08-13 20:45:00
346	21	9	3	3	60.00	3	2026-08-13 17:00:00
347	21	10	3	3	60.00	3	2026-08-13 16:16:00
348	21	11	10	11	60.00	3	2026-08-13 17:28:00
349	21	14	3	4	60.00	3	2026-08-13 16:34:00
350	21	15	6	5	60.00	3	2026-08-13 19:48:00
351	21	16	2	3	60.00	3	2026-08-13 20:54:00
352	21	17	5	5	60.00	3	2026-08-13 14:04:00
353	21	19	6	6	60.00	3	2026-08-13 18:57:00
354	21	21	4	3	60.00	3	2026-08-13 17:45:00
355	22	2	2	3	60.00	3	2026-08-14 18:56:00
356	22	4	2	3	60.00	3	2026-08-14 20:45:00
357	22	5	4	4	60.00	3	2026-08-14 20:36:00
358	22	6	5	6	60.00	3	2026-08-14 20:28:00
359	22	9	3	3	60.00	3	2026-08-14 14:27:00
360	22	10	3	3	60.00	3	2026-08-14 20:40:00
361	22	11	10	10	60.00	3	2026-08-14 19:58:00
362	22	12	6	5	60.00	3	2026-08-14 17:35:00
363	22	13	7	7	60.00	3	2026-08-14 20:00:00
364	22	14	5	3	60.00	3	2026-08-14 20:26:00
365	22	15	6	6	60.00	3	2026-08-14 18:37:00
366	22	18	4	4	60.00	3	2026-08-14 20:18:00
367	22	22	1	3	60.00	3	2026-08-14 18:38:00
368	23	1	3	3	60.00	2	2026-08-15 16:31:00
369	23	2	2	2	60.00	2	2026-08-15 18:35:00
370	23	4	3	2	60.00	2	2026-08-15 19:53:00
371	23	5	2	4	60.00	2	2026-08-15 14:10:00
372	23	6	5	5	60.00	2	2026-08-15 20:14:00
373	23	7	3	3	60.00	2	2026-08-15 19:26:00
374	23	10	2	3	60.00	2	2026-08-15 15:41:00
375	23	11	10	10	60.00	2	2026-08-15 16:38:00
376	23	12	5	6	60.00	2	2026-08-15 17:57:00
377	23	13	8	7	60.00	2	2026-08-15 15:29:00
378	23	14	5	5	60.00	2	2026-08-15 17:37:00
379	23	15	5	6	60.00	2	2026-08-15 18:41:00
380	23	16	2	2	60.00	2	2026-08-15 17:04:00
381	23	17	5	5	60.00	2	2026-08-15 20:17:00
382	23	18	4	4	60.00	2	2026-08-15 15:09:00
383	23	19	6	6	60.00	2	2026-08-15 20:54:00
384	23	21	3	4	60.00	2	2026-08-15 19:08:00
385	23	22	2	1	60.00	2	2026-08-15 16:58:00
386	24	1	2	3	60.00	2	2026-08-16 18:19:00
387	24	4	3	3	60.00	2	2026-08-16 16:26:00
388	24	7	3	3	60.00	2	2026-08-16 20:05:00
389	24	8	4	4	60.00	2	2026-08-16 16:40:00
390	24	9	3	3	60.00	2	2026-08-16 20:49:00
391	24	10	2	2	60.00	2	2026-08-16 20:48:00
392	24	11	9	10	60.00	2	2026-08-16 19:27:00
393	24	13	8	8	60.00	2	2026-08-16 18:12:00
394	24	16	3	2	60.00	2	2026-08-16 15:01:00
395	24	17	5	5	60.00	2	2026-08-16 15:44:00
396	24	18	4	4	60.00	2	2026-08-16 17:32:00
397	24	19	6	6	60.00	2	2026-08-16 16:18:00
398	24	21	4	3	60.00	2	2026-08-16 16:27:00
399	25	1	3	2	60.00	2	2026-08-17 18:46:00
400	25	2	3	2	60.00	2	2026-08-17 17:12:00
401	25	4	4	3	60.00	2	2026-08-17 15:22:00
402	25	5	3	2	60.00	2	2026-08-17 18:31:00
403	25	6	4	5	60.00	2	2026-08-17 16:15:00
404	25	7	3	3	60.00	2	2026-08-17 20:36:00
405	25	8	4	4	60.00	2	2026-08-17 20:32:00
406	25	9	3	3	60.00	2	2026-08-17 19:14:00
407	25	11	10	9	60.00	2	2026-08-17 14:52:00
408	25	12	5	5	60.00	2	2026-08-17 16:51:00
409	25	13	8	8	60.00	2	2026-08-17 14:54:00
410	25	14	4	5	60.00	2	2026-08-17 19:41:00
411	25	15	4	5	60.00	2	2026-08-17 18:17:00
412	25	16	2	3	60.00	2	2026-08-17 15:07:00
413	25	18	3	4	60.00	2	2026-08-17 19:54:00
414	25	19	6	6	60.00	2	2026-08-17 14:08:00
415	25	21	3	4	60.00	2	2026-08-17 14:26:00
416	25	22	3	2	60.00	2	2026-08-17 19:28:00
417	26	2	3	3	60.00	3	2026-08-18 20:14:00
418	26	4	4	4	60.00	3	2026-08-18 18:30:00
419	26	5	2	3	60.00	3	2026-08-18 14:06:00
420	26	6	5	4	60.00	3	2026-08-18 16:53:00
421	26	7	4	3	60.00	3	2026-08-18 18:23:00
422	26	8	4	4	60.00	3	2026-08-18 17:08:00
423	26	9	2	3	60.00	3	2026-08-18 14:16:00
424	26	10	2	2	60.00	3	2026-08-18 15:29:00
425	26	11	10	10	60.00	3	2026-08-18 14:48:00
426	26	13	9	8	60.00	3	2026-08-18 14:49:00
427	26	14	5	4	60.00	3	2026-08-18 18:08:00
428	26	15	5	4	60.00	3	2026-08-18 18:59:00
429	26	16	3	2	60.00	3	2026-08-18 20:58:00
430	26	17	5	5	60.00	3	2026-08-18 19:52:00
431	26	18	5	3	60.00	3	2026-08-18 18:56:00
432	26	21	4	3	60.00	3	2026-08-18 19:48:00
433	26	22	2	3	60.00	3	2026-08-18 16:28:00
434	27	1	4	3	60.00	2	2026-08-19 17:15:00
435	27	2	3	3	60.00	2	2026-08-19 19:42:00
436	27	4	2	4	60.00	2	2026-08-19 20:43:00
437	27	5	3	2	60.00	2	2026-08-19 19:16:00
438	27	8	4	4	60.00	2	2026-08-19 19:45:00
439	27	9	4	2	60.00	2	2026-08-19 18:47:00
440	27	10	3	2	60.00	2	2026-08-19 16:28:00
441	27	11	10	10	60.00	2	2026-08-19 15:47:00
442	27	12	4	5	60.00	2	2026-08-19 16:35:00
443	27	13	8	9	60.00	2	2026-08-19 14:21:00
444	27	15	5	5	60.00	2	2026-08-19 18:03:00
445	27	16	2	3	60.00	2	2026-08-19 17:50:00
446	27	17	5	5	60.00	2	2026-08-19 18:14:00
447	27	18	5	5	60.00	2	2026-08-19 15:26:00
448	27	19	6	6	60.00	2	2026-08-19 15:56:00
449	27	21	3	4	60.00	2	2026-08-19 16:13:00
450	27	22	1	2	60.00	2	2026-08-19 18:52:00
451	28	1	3	4	60.00	2	2026-08-20 20:43:00
452	28	2	4	3	60.00	2	2026-08-20 20:44:00
453	28	4	2	2	60.00	2	2026-08-20 19:52:00
454	28	5	3	3	60.00	2	2026-08-20 14:29:00
455	28	6	5	5	60.00	2	2026-08-20 14:11:00
456	28	7	4	4	60.00	2	2026-08-20 20:14:00
457	28	8	3	4	60.00	2	2026-08-20 19:25:00
458	28	9	3	4	60.00	2	2026-08-20 18:00:00
459	28	10	4	3	60.00	2	2026-08-20 14:44:00
460	28	11	11	10	60.00	2	2026-08-20 14:18:00
461	28	12	5	4	60.00	2	2026-08-20 16:48:00
462	28	13	8	8	60.00	2	2026-08-20 17:10:00
463	28	14	3	5	60.00	2	2026-08-20 20:51:00
464	28	15	5	5	60.00	2	2026-08-20 16:43:00
465	28	18	4	5	60.00	2	2026-08-20 18:55:00
466	28	19	6	6	60.00	2	2026-08-20 18:38:00
467	28	21	3	3	60.00	2	2026-08-20 16:13:00
468	29	1	3	3	60.00	3	2026-08-21 19:38:00
469	29	2	3	4	60.00	3	2026-08-21 18:12:00
470	29	5	3	3	60.00	3	2026-08-21 14:54:00
471	29	6	6	5	60.00	3	2026-08-21 18:25:00
472	29	7	3	4	60.00	3	2026-08-21 18:16:00
473	29	9	3	3	60.00	3	2026-08-21 16:25:00
474	29	10	3	4	60.00	3	2026-08-21 15:29:00
475	29	11	10	11	60.00	3	2026-08-21 18:00:00
476	29	12	6	5	60.00	3	2026-08-21 19:10:00
477	29	13	8	8	60.00	3	2026-08-21 15:36:00
478	29	14	4	3	60.00	3	2026-08-21 19:46:00
479	29	15	5	5	60.00	3	2026-08-21 20:31:00
480	29	16	2	2	60.00	3	2026-08-21 14:42:00
481	29	18	3	4	60.00	3	2026-08-21 17:56:00
482	29	21	4	3	60.00	3	2026-08-21 19:53:00
483	29	22	3	1	60.00	3	2026-08-21 18:36:00
484	30	1	2	3	60.00	2	2026-08-22 14:15:00
485	30	2	3	3	60.00	2	2026-08-22 15:40:00
486	30	5	3	3	60.00	2	2026-08-22 16:59:00
487	30	7	4	3	60.00	2	2026-08-22 19:01:00
488	30	8	4	3	60.00	2	2026-08-22 14:13:00
489	30	11	9	10	60.00	2	2026-08-22 18:09:00
490	30	12	5	6	60.00	2	2026-08-22 18:42:00
491	30	13	8	8	60.00	2	2026-08-22 17:38:00
492	30	14	3	4	60.00	2	2026-08-22 15:06:00
493	30	15	6	5	60.00	2	2026-08-22 19:26:00
494	30	16	2	2	60.00	2	2026-08-22 17:57:00
495	30	17	6	5	60.00	2	2026-08-22 18:48:00
496	30	18	4	3	60.00	2	2026-08-22 18:34:00
497	30	21	2	4	60.00	2	2026-08-22 18:26:00
498	30	22	3	3	60.00	2	2026-08-22 17:14:00
499	31	2	2	3	60.00	3	2026-08-23 19:08:00
500	31	4	3	2	60.00	3	2026-08-23 17:50:00
501	31	5	3	3	60.00	3	2026-08-23 18:25:00
502	31	6	6	6	60.00	3	2026-08-23 19:43:00
503	31	7	3	4	60.00	3	2026-08-23 20:05:00
504	31	8	5	4	60.00	3	2026-08-23 17:05:00
505	31	9	3	3	60.00	3	2026-08-23 18:02:00
506	31	11	11	9	60.00	3	2026-08-23 16:45:00
507	31	12	5	5	60.00	3	2026-08-23 19:31:00
508	31	13	9	8	60.00	3	2026-08-23 16:12:00
509	31	14	5	3	60.00	3	2026-08-23 19:14:00
510	31	15	5	6	60.00	3	2026-08-23 15:41:00
511	31	16	2	2	60.00	3	2026-08-23 20:25:00
512	31	17	6	6	60.00	3	2026-08-23 15:33:00
513	31	18	4	4	60.00	3	2026-08-23 18:18:00
514	31	19	7	6	60.00	3	2026-08-23 16:22:00
515	31	21	4	2	60.00	3	2026-08-23 15:29:00
516	31	22	2	3	60.00	3	2026-08-23 15:26:00
517	32	1	3	2	60.00	3	2026-08-24 14:35:00
518	32	2	3	2	60.00	3	2026-08-24 15:57:00
519	32	4	3	3	60.00	3	2026-08-24 17:47:00
520	32	5	3	3	60.00	3	2026-08-24 15:14:00
521	32	6	6	6	60.00	3	2026-08-24 16:09:00
522	32	7	3	3	60.00	3	2026-08-24 19:42:00
523	32	8	5	5	60.00	3	2026-08-24 14:54:00
524	32	9	2	3	60.00	3	2026-08-24 18:55:00
525	32	10	4	3	60.00	3	2026-08-24 16:25:00
526	32	11	10	11	60.00	3	2026-08-24 18:51:00
527	32	13	8	9	60.00	3	2026-08-24 17:55:00
528	32	14	4	5	60.00	3	2026-08-24 19:33:00
529	32	15	5	5	60.00	3	2026-08-24 19:13:00
530	32	16	2	2	60.00	3	2026-08-24 18:55:00
531	32	17	5	6	60.00	3	2026-08-24 16:30:00
532	32	18	4	4	60.00	3	2026-08-24 17:27:00
533	32	19	6	7	60.00	3	2026-08-24 16:54:00
534	32	21	4	4	60.00	3	2026-08-24 15:36:00
535	32	22	2	2	60.00	3	2026-08-24 20:15:00
536	33	4	4	3	60.00	3	2026-08-25 19:41:00
537	33	6	5	6	60.00	3	2026-08-25 19:32:00
538	33	7	3	3	60.00	3	2026-08-25 17:39:00
539	33	8	4	5	60.00	3	2026-08-25 20:10:00
540	33	10	4	4	60.00	3	2026-08-25 18:25:00
541	33	11	10	10	60.00	3	2026-08-25 16:14:00
542	33	12	5	5	60.00	3	2026-08-25 18:41:00
543	33	14	4	4	60.00	3	2026-08-25 19:37:00
544	33	15	5	5	60.00	3	2026-08-25 15:54:00
545	33	16	2	2	60.00	3	2026-08-25 19:44:00
546	33	17	4	5	60.00	3	2026-08-25 14:06:00
547	33	19	6	6	60.00	3	2026-08-25 20:25:00
548	33	22	3	2	60.00	3	2026-08-25 15:05:00
549	34	1	2	3	60.00	3	2026-08-26 20:18:00
550	34	2	4	3	60.00	3	2026-08-26 16:12:00
551	34	4	2	4	60.00	3	2026-08-26 15:10:00
552	34	5	2	3	60.00	3	2026-08-26 15:16:00
553	34	6	6	5	60.00	3	2026-08-26 20:51:00
554	34	7	3	3	60.00	3	2026-08-26 16:41:00
555	34	8	3	4	60.00	3	2026-08-26 15:54:00
556	34	9	3	2	60.00	3	2026-08-26 19:29:00
557	34	10	4	4	60.00	3	2026-08-26 17:12:00
558	34	11	11	10	60.00	3	2026-08-26 14:11:00
559	34	12	5	5	60.00	3	2026-08-26 19:28:00
560	34	13	8	8	60.00	3	2026-08-26 14:31:00
561	34	14	3	4	60.00	3	2026-08-26 16:29:00
562	34	15	5	5	60.00	3	2026-08-26 20:48:00
563	34	16	1	2	60.00	3	2026-08-26 14:34:00
564	34	17	5	4	60.00	3	2026-08-26 20:24:00
565	34	18	4	4	60.00	3	2026-08-26 17:49:00
566	34	19	6	6	60.00	3	2026-08-26 15:29:00
567	34	21	3	4	60.00	3	2026-08-26 17:24:00
568	34	22	2	3	60.00	3	2026-08-26 15:40:00
569	35	1	3	2	60.00	3	2026-08-27 20:53:00
570	35	4	4	2	60.00	3	2026-08-27 15:28:00
571	35	5	3	2	60.00	3	2026-08-27 17:00:00
572	35	6	5	6	60.00	3	2026-08-27 14:39:00
573	35	7	3	3	60.00	3	2026-08-27 16:46:00
574	35	9	3	3	60.00	3	2026-08-27 18:43:00
575	35	10	4	4	60.00	3	2026-08-27 16:20:00
576	35	11	10	11	60.00	3	2026-08-27 18:42:00
577	35	12	5	5	60.00	3	2026-08-27 15:55:00
578	35	13	8	8	60.00	3	2026-08-27 14:02:00
579	35	14	3	3	60.00	3	2026-08-27 18:39:00
580	35	15	5	5	60.00	3	2026-08-27 15:38:00
581	35	16	2	1	60.00	3	2026-08-27 19:31:00
582	35	17	4	5	60.00	3	2026-08-27 20:40:00
583	35	18	3	4	60.00	3	2026-08-27 20:23:00
584	35	19	7	6	60.00	3	2026-08-27 16:33:00
585	35	21	3	3	60.00	3	2026-08-27 14:13:00
586	35	22	2	2	60.00	3	2026-08-27 18:24:00
587	36	1	3	3	60.00	2	2026-08-28 17:49:00
588	36	2	3	4	60.00	2	2026-08-28 17:28:00
589	36	4	3	4	60.00	2	2026-08-28 16:38:00
590	36	5	3	3	60.00	2	2026-08-28 14:19:00
591	36	6	5	5	60.00	2	2026-08-28 14:49:00
592	36	7	3	3	60.00	2	2026-08-28 18:32:00
593	36	9	3	3	60.00	2	2026-08-28 17:22:00
594	36	10	4	4	60.00	2	2026-08-28 15:14:00
595	36	11	11	10	60.00	2	2026-08-28 17:36:00
596	36	12	5	5	60.00	2	2026-08-28 20:30:00
597	36	13	9	8	60.00	2	2026-08-28 20:58:00
598	36	14	4	3	60.00	2	2026-08-28 19:51:00
599	36	15	5	5	60.00	2	2026-08-28 20:21:00
600	36	16	1	2	60.00	2	2026-08-28 20:07:00
601	36	17	6	4	60.00	2	2026-08-28 14:40:00
602	36	18	4	3	60.00	2	2026-08-28 18:02:00
603	36	19	6	7	60.00	2	2026-08-28 18:44:00
604	36	21	2	3	60.00	2	2026-08-28 17:48:00
605	36	22	2	2	60.00	2	2026-08-28 17:18:00
606	37	1	3	3	60.00	3	2026-08-29 16:13:00
607	37	2	4	3	60.00	3	2026-08-29 18:48:00
608	37	4	3	3	60.00	3	2026-08-29 19:44:00
609	37	5	4	3	60.00	3	2026-08-29 14:16:00
610	37	6	6	5	60.00	3	2026-08-29 16:03:00
611	37	8	4	3	60.00	3	2026-08-29 19:54:00
612	37	9	3	3	60.00	3	2026-08-29 14:18:00
613	37	10	3	4	60.00	3	2026-08-29 17:32:00
614	37	11	10	11	60.00	3	2026-08-29 17:55:00
615	37	12	5	5	60.00	3	2026-08-29 18:29:00
616	37	13	8	9	60.00	3	2026-08-29 15:59:00
617	37	14	3	4	60.00	3	2026-08-29 19:10:00
618	37	15	5	5	60.00	3	2026-08-29 19:19:00
619	37	17	5	6	60.00	3	2026-08-29 19:16:00
620	37	19	6	6	60.00	3	2026-08-29 18:17:00
621	37	21	2	2	60.00	3	2026-08-29 19:08:00
622	37	22	3	2	60.00	3	2026-08-29 20:40:00
623	38	1	3	3	60.00	3	2026-08-30 14:08:00
624	38	2	4	4	60.00	3	2026-08-30 18:17:00
625	38	4	4	3	60.00	3	2026-08-30 15:14:00
626	38	5	2	4	60.00	3	2026-08-30 15:32:00
627	38	6	5	6	60.00	3	2026-08-30 15:54:00
628	38	7	3	3	60.00	3	2026-08-30 15:14:00
629	38	8	4	4	60.00	3	2026-08-30 16:26:00
630	38	9	3	3	60.00	3	2026-08-30 20:13:00
631	38	13	8	8	60.00	3	2026-08-30 20:29:00
632	38	14	4	3	60.00	3	2026-08-30 18:47:00
633	38	15	4	5	60.00	3	2026-08-30 18:47:00
634	38	16	2	1	60.00	3	2026-08-30 18:06:00
635	38	17	5	5	60.00	3	2026-08-30 15:33:00
636	38	19	5	6	60.00	3	2026-08-30 18:48:00
637	38	21	3	2	60.00	3	2026-08-30 17:25:00
638	38	22	2	3	60.00	3	2026-08-30 17:10:00
639	39	2	4	4	60.00	2	2026-08-31 20:52:00
640	39	4	3	4	60.00	2	2026-08-31 19:22:00
641	39	6	6	5	60.00	2	2026-08-31 16:21:00
642	39	7	2	3	60.00	2	2026-08-31 15:10:00
643	39	8	5	4	60.00	2	2026-08-31 18:50:00
644	39	10	3	3	60.00	2	2026-08-31 14:05:00
645	39	11	9	10	60.00	2	2026-08-31 20:04:00
646	39	12	5	5	60.00	2	2026-08-31 16:30:00
647	39	13	8	8	60.00	2	2026-08-31 16:33:00
648	39	14	4	4	60.00	2	2026-08-31 18:03:00
649	39	15	6	4	60.00	2	2026-08-31 14:30:00
650	39	16	2	2	60.00	2	2026-08-31 17:38:00
651	39	17	6	5	60.00	2	2026-08-31 18:22:00
652	39	18	3	4	60.00	2	2026-08-31 18:46:00
653	39	19	6	5	60.00	2	2026-08-31 18:14:00
654	39	22	2	2	60.00	2	2026-08-31 17:40:00
655	40	1	3	3	60.00	2	2026-09-01 20:58:00
656	40	2	3	4	60.00	2	2026-09-01 16:53:00
657	40	5	3	2	60.00	2	2026-09-01 18:38:00
658	40	6	5	6	60.00	2	2026-09-01 19:54:00
659	40	7	2	2	60.00	2	2026-09-01 14:31:00
660	40	8	4	5	60.00	2	2026-09-01 15:33:00
661	40	9	3	3	60.00	2	2026-09-01 20:12:00
662	40	10	3	3	60.00	2	2026-09-01 20:30:00
663	40	11	10	9	60.00	2	2026-09-01 17:46:00
664	40	12	5	5	60.00	2	2026-09-01 15:49:00
665	40	13	9	8	60.00	2	2026-09-01 19:08:00
666	40	14	3	4	60.00	2	2026-09-01 19:55:00
667	40	15	5	6	60.00	2	2026-09-01 19:54:00
668	40	16	1	2	60.00	2	2026-09-01 14:06:00
669	40	17	5	6	60.00	2	2026-09-01 14:36:00
670	40	18	4	3	60.00	2	2026-09-01 16:12:00
671	40	19	6	6	60.00	2	2026-09-01 20:28:00
672	40	21	3	3	60.00	2	2026-09-01 16:07:00
673	40	22	3	2	60.00	2	2026-09-01 14:13:00
674	41	2	3	3	60.00	2	2026-09-02 17:11:00
675	41	4	3	3	60.00	2	2026-09-02 17:31:00
676	41	5	3	3	60.00	2	2026-09-02 17:29:00
677	41	6	5	5	60.00	2	2026-09-02 18:36:00
678	41	7	3	2	60.00	2	2026-09-02 16:35:00
679	41	8	5	4	60.00	2	2026-09-02 17:25:00
680	41	9	3	3	60.00	2	2026-09-02 18:10:00
681	41	10	3	3	60.00	2	2026-09-02 15:52:00
682	41	11	9	10	60.00	2	2026-09-02 18:50:00
683	41	12	5	5	60.00	2	2026-09-02 19:42:00
684	41	14	3	3	60.00	2	2026-09-02 14:37:00
685	41	15	5	5	60.00	2	2026-09-02 20:28:00
686	41	17	5	5	60.00	2	2026-09-02 19:52:00
687	41	18	4	4	60.00	2	2026-09-02 17:41:00
688	41	19	6	6	60.00	2	2026-09-02 18:57:00
689	41	21	3	3	60.00	2	2026-09-02 19:09:00
690	41	22	3	3	60.00	2	2026-09-02 18:28:00
691	42	1	2	3	60.00	3	2026-09-03 18:27:00
692	42	2	3	3	60.00	3	2026-09-03 15:11:00
693	42	4	2	3	60.00	3	2026-09-03 20:46:00
694	42	5	2	3	60.00	3	2026-09-03 18:36:00
695	42	7	3	3	60.00	3	2026-09-03 14:37:00
696	42	8	4	5	60.00	3	2026-09-03 19:46:00
697	42	10	3	3	60.00	3	2026-09-03 17:33:00
698	42	12	4	5	60.00	3	2026-09-03 19:47:00
699	42	13	9	9	60.00	3	2026-09-03 20:37:00
700	42	14	4	3	60.00	3	2026-09-03 18:49:00
701	42	15	4	5	60.00	3	2026-09-03 18:46:00
702	42	16	2	1	60.00	3	2026-09-03 16:10:00
703	42	18	5	4	60.00	3	2026-09-03 16:03:00
704	42	19	7	6	60.00	3	2026-09-03 14:42:00
705	42	21	4	3	60.00	3	2026-09-03 14:18:00
706	42	22	2	3	60.00	3	2026-09-03 20:50:00
707	43	1	3	2	60.00	3	2026-09-04 16:41:00
708	43	2	3	3	60.00	3	2026-09-04 19:43:00
709	43	4	3	2	60.00	3	2026-09-04 19:44:00
710	43	5	3	2	60.00	3	2026-09-04 19:00:00
711	43	6	5	5	60.00	3	2026-09-04 18:06:00
712	43	7	3	3	60.00	3	2026-09-04 16:12:00
713	43	8	4	4	60.00	3	2026-09-04 18:42:00
714	43	9	4	3	60.00	3	2026-09-04 19:07:00
715	43	10	4	3	60.00	3	2026-09-04 15:24:00
716	43	12	5	4	60.00	3	2026-09-04 14:44:00
717	43	13	8	9	60.00	3	2026-09-04 19:29:00
718	43	14	3	4	60.00	3	2026-09-04 19:57:00
719	43	15	5	4	60.00	3	2026-09-04 15:49:00
720	43	16	1	2	60.00	3	2026-09-04 17:21:00
721	43	17	5	5	60.00	3	2026-09-04 15:28:00
722	43	19	5	7	60.00	3	2026-09-04 15:41:00
723	43	21	2	4	60.00	3	2026-09-04 15:39:00
724	44	1	3	3	60.00	2	2026-09-05 19:12:00
725	44	2	2	3	60.00	2	2026-09-05 19:12:00
726	44	4	3	3	60.00	2	2026-09-05 19:44:00
727	44	5	2	3	60.00	2	2026-09-05 19:12:00
728	44	6	6	5	60.00	2	2026-09-05 15:31:00
729	44	7	3	3	60.00	2	2026-09-05 17:34:00
730	44	8	4	4	60.00	2	2026-09-05 14:21:00
731	44	9	3	4	60.00	2	2026-09-05 17:07:00
732	44	10	4	4	60.00	2	2026-09-05 17:43:00
733	44	11	11	9	60.00	2	2026-09-05 15:59:00
734	44	12	4	5	60.00	2	2026-09-05 19:01:00
735	44	14	4	3	60.00	2	2026-09-05 14:11:00
736	44	16	2	1	60.00	2	2026-09-05 17:39:00
737	44	17	5	5	60.00	2	2026-09-05 14:31:00
738	44	18	4	5	60.00	2	2026-09-05 20:12:00
739	44	19	5	5	60.00	2	2026-09-05 16:07:00
740	44	21	3	2	60.00	2	2026-09-05 16:53:00
741	44	22	2	2	60.00	2	2026-09-05 18:11:00
742	45	1	3	3	60.00	3	2026-09-06 18:11:00
743	45	2	4	2	60.00	3	2026-09-06 14:04:00
744	45	4	4	3	60.00	3	2026-09-06 18:20:00
745	45	5	3	2	60.00	3	2026-09-06 15:49:00
746	45	6	5	6	60.00	3	2026-09-06 19:26:00
747	45	7	3	3	60.00	3	2026-09-06 14:30:00
748	45	8	3	4	60.00	3	2026-09-06 15:13:00
749	45	9	2	3	60.00	3	2026-09-06 16:08:00
750	45	10	3	4	60.00	3	2026-09-06 16:12:00
751	45	11	11	11	60.00	3	2026-09-06 14:17:00
752	45	13	8	8	60.00	3	2026-09-06 20:21:00
753	45	14	4	4	60.00	3	2026-09-06 20:50:00
754	45	15	5	5	60.00	3	2026-09-06 18:35:00
755	45	16	3	2	60.00	3	2026-09-06 17:55:00
756	45	17	4	5	60.00	3	2026-09-06 16:00:00
757	45	18	4	4	60.00	3	2026-09-06 15:20:00
758	45	19	7	5	60.00	3	2026-09-06 15:58:00
759	45	21	3	3	60.00	3	2026-09-06 14:30:00
760	45	22	1	2	60.00	3	2026-09-06 18:25:00
761	46	1	3	3	60.00	2	2026-09-07 15:34:00
762	46	2	4	4	60.00	2	2026-09-07 20:44:00
763	46	4	3	4	60.00	2	2026-09-07 16:22:00
764	46	5	2	3	60.00	2	2026-09-07 16:03:00
765	46	6	4	5	60.00	2	2026-09-07 18:33:00
766	46	7	4	3	60.00	2	2026-09-07 19:52:00
767	46	8	5	3	60.00	2	2026-09-07 16:51:00
768	46	9	3	2	60.00	2	2026-09-07 15:57:00
769	46	10	2	3	60.00	2	2026-09-07 15:18:00
770	46	11	10	11	60.00	2	2026-09-07 16:07:00
771	46	12	5	4	60.00	2	2026-09-07 18:40:00
772	46	13	9	8	60.00	2	2026-09-07 15:30:00
773	46	14	4	4	60.00	2	2026-09-07 16:12:00
774	46	16	3	3	60.00	2	2026-09-07 19:21:00
775	46	17	5	4	60.00	2	2026-09-07 17:37:00
776	46	18	5	4	60.00	2	2026-09-07 17:29:00
777	46	19	6	7	60.00	2	2026-09-07 15:50:00
778	46	21	3	3	60.00	2	2026-09-07 20:54:00
779	46	22	1	1	60.00	2	2026-09-07 15:39:00
780	47	2	4	4	60.00	3	2026-09-08 14:19:00
781	47	4	3	3	60.00	3	2026-09-08 17:22:00
782	47	5	3	2	60.00	3	2026-09-08 18:33:00
783	47	7	3	4	60.00	3	2026-09-08 14:34:00
784	47	8	4	5	60.00	3	2026-09-08 18:25:00
785	47	9	4	3	60.00	3	2026-09-08 18:03:00
786	47	10	3	2	60.00	3	2026-09-08 19:54:00
787	47	11	10	10	60.00	3	2026-09-08 16:22:00
788	47	14	3	4	60.00	3	2026-09-08 19:26:00
789	47	15	4	5	60.00	3	2026-09-08 19:57:00
790	47	16	3	3	60.00	3	2026-09-08 14:09:00
791	47	17	6	5	60.00	3	2026-09-08 16:04:00
792	47	18	3	5	60.00	3	2026-09-08 14:00:00
793	47	21	4	3	60.00	3	2026-09-08 17:45:00
794	48	1	3	3	60.00	3	2026-09-09 18:40:00
795	48	2	3	4	60.00	3	2026-09-09 20:06:00
796	48	4	3	3	60.00	3	2026-09-09 20:20:00
797	48	5	3	3	60.00	3	2026-09-09 16:43:00
798	48	6	6	4	60.00	3	2026-09-09 18:22:00
799	48	7	4	3	60.00	3	2026-09-09 16:23:00
800	48	8	4	4	60.00	3	2026-09-09 14:13:00
801	48	9	3	4	60.00	3	2026-09-09 20:57:00
802	48	10	4	3	60.00	3	2026-09-09 20:34:00
803	48	11	10	10	60.00	3	2026-09-09 17:29:00
804	48	12	5	5	60.00	3	2026-09-09 14:30:00
805	48	13	8	9	60.00	3	2026-09-09 20:28:00
806	48	14	4	3	60.00	3	2026-09-09 15:45:00
807	48	15	5	4	60.00	3	2026-09-09 15:08:00
808	48	16	2	3	60.00	3	2026-09-09 16:08:00
809	48	18	4	3	60.00	3	2026-09-09 14:01:00
810	48	19	6	6	60.00	3	2026-09-09 15:06:00
811	48	21	4	4	60.00	3	2026-09-09 14:30:00
812	48	22	2	1	60.00	3	2026-09-09 16:42:00
813	49	2	3	3	60.00	3	2026-09-10 19:31:00
814	49	4	4	3	60.00	3	2026-09-10 19:43:00
815	49	5	2	3	60.00	3	2026-09-10 19:37:00
816	49	6	5	6	60.00	3	2026-09-10 14:23:00
817	49	7	4	4	60.00	3	2026-09-10 20:25:00
818	49	8	3	4	60.00	3	2026-09-10 16:48:00
819	49	9	3	3	60.00	3	2026-09-10 20:50:00
820	49	11	11	10	60.00	3	2026-09-10 17:31:00
821	49	12	4	5	60.00	3	2026-09-10 14:07:00
822	49	13	8	8	60.00	3	2026-09-10 14:06:00
823	49	14	3	4	60.00	3	2026-09-10 19:01:00
824	49	15	5	5	60.00	3	2026-09-10 15:19:00
825	49	16	2	2	60.00	3	2026-09-10 19:48:00
826	49	17	4	6	60.00	3	2026-09-10 15:18:00
827	49	18	4	4	60.00	3	2026-09-10 18:21:00
828	49	19	6	6	60.00	3	2026-09-10 20:02:00
829	49	22	1	2	60.00	3	2026-09-10 16:54:00
830	50	1	3	3	60.00	3	2026-09-11 17:22:00
831	50	2	3	3	60.00	3	2026-09-11 19:19:00
832	50	5	3	2	60.00	3	2026-09-11 14:21:00
833	50	6	5	5	60.00	3	2026-09-11 17:42:00
834	50	7	2	4	60.00	3	2026-09-11 16:01:00
835	50	8	4	3	60.00	3	2026-09-11 17:36:00
836	50	9	2	3	60.00	3	2026-09-11 14:44:00
837	50	10	4	4	60.00	3	2026-09-11 20:48:00
838	50	11	10	11	60.00	3	2026-09-11 16:27:00
839	50	12	5	4	60.00	3	2026-09-11 20:54:00
840	50	13	8	8	60.00	3	2026-09-11 16:36:00
841	50	14	4	3	60.00	3	2026-09-11 19:54:00
842	50	15	5	5	60.00	3	2026-09-11 14:36:00
843	50	16	2	2	60.00	3	2026-09-11 16:50:00
844	50	17	6	4	60.00	3	2026-09-11 20:19:00
845	50	18	4	4	60.00	3	2026-09-11 17:25:00
846	50	19	7	6	60.00	3	2026-09-11 15:56:00
847	50	21	3	4	60.00	3	2026-09-11 18:31:00
848	51	1	3	3	60.00	2	2026-09-12 17:31:00
849	51	2	3	3	60.00	2	2026-09-12 15:10:00
850	51	4	3	4	60.00	2	2026-09-12 19:35:00
851	51	7	3	2	60.00	2	2026-09-12 14:55:00
852	51	8	4	4	60.00	2	2026-09-12 20:04:00
853	51	9	3	2	60.00	2	2026-09-12 19:42:00
854	51	10	3	4	60.00	2	2026-09-12 15:07:00
855	51	11	10	10	60.00	2	2026-09-12 18:42:00
856	51	14	4	4	60.00	2	2026-09-12 15:38:00
857	51	15	5	5	60.00	2	2026-09-12 20:37:00
858	51	16	2	2	60.00	2	2026-09-12 17:13:00
859	51	17	5	6	60.00	2	2026-09-12 17:26:00
860	51	18	3	4	60.00	2	2026-09-12 18:23:00
861	51	19	7	7	60.00	2	2026-09-12 17:30:00
862	52	1	2	3	60.00	2	2026-09-13 17:47:00
863	52	2	2	3	60.00	2	2026-09-13 20:06:00
864	52	4	4	3	60.00	2	2026-09-13 14:22:00
865	52	5	4	3	60.00	2	2026-09-13 19:20:00
866	52	6	5	5	60.00	2	2026-09-13 19:41:00
867	52	7	3	3	60.00	2	2026-09-13 14:25:00
868	52	8	5	4	60.00	2	2026-09-13 14:07:00
869	52	9	3	3	60.00	2	2026-09-13 20:38:00
870	52	10	3	3	60.00	2	2026-09-13 17:30:00
871	52	11	10	10	60.00	2	2026-09-13 19:37:00
872	52	12	5	5	60.00	2	2026-09-13 14:26:00
873	52	13	7	8	60.00	2	2026-09-13 20:56:00
874	52	14	4	4	60.00	2	2026-09-13 18:41:00
875	52	15	5	5	60.00	2	2026-09-13 17:12:00
876	52	17	6	5	60.00	2	2026-09-13 17:38:00
877	52	18	4	3	60.00	2	2026-09-13 15:36:00
878	52	19	5	7	60.00	2	2026-09-13 20:58:00
879	52	21	2	3	60.00	2	2026-09-13 14:14:00
880	52	22	2	1	60.00	2	2026-09-13 16:47:00
881	53	1	3	2	60.00	3	2026-09-14 19:33:00
882	53	2	3	2	60.00	3	2026-09-14 14:08:00
883	53	5	3	4	60.00	3	2026-09-14 17:18:00
884	53	6	5	5	60.00	3	2026-09-14 18:20:00
885	53	7	2	3	60.00	3	2026-09-14 20:09:00
886	53	9	2	3	60.00	3	2026-09-14 14:12:00
887	53	10	3	3	60.00	3	2026-09-14 17:16:00
888	53	11	10	10	60.00	3	2026-09-14 17:02:00
889	53	13	7	7	60.00	3	2026-09-14 17:07:00
890	53	15	5	5	60.00	3	2026-09-14 15:55:00
891	53	16	3	2	60.00	3	2026-09-14 20:17:00
892	53	17	5	6	60.00	3	2026-09-14 18:00:00
893	53	18	3	4	60.00	3	2026-09-14 14:15:00
894	53	19	6	5	60.00	3	2026-09-14 14:18:00
895	53	21	2	2	60.00	3	2026-09-14 16:37:00
896	53	22	2	2	60.00	3	2026-09-14 15:01:00
897	54	1	4	3	60.00	3	2026-09-15 17:05:00
898	54	2	4	3	60.00	3	2026-09-15 15:27:00
899	54	4	4	4	60.00	3	2026-09-15 16:29:00
900	54	5	3	3	60.00	3	2026-09-15 17:33:00
901	54	6	5	5	60.00	3	2026-09-15 17:27:00
902	54	7	3	2	60.00	3	2026-09-15 15:08:00
903	54	8	4	5	60.00	3	2026-09-15 18:27:00
904	54	9	3	2	60.00	3	2026-09-15 14:32:00
905	54	10	3	3	60.00	3	2026-09-15 17:42:00
906	54	11	10	10	60.00	3	2026-09-15 16:37:00
907	54	12	5	5	60.00	3	2026-09-15 19:42:00
908	54	13	7	7	60.00	3	2026-09-15 14:05:00
909	54	14	4	4	60.00	3	2026-09-15 18:46:00
910	54	15	6	5	60.00	3	2026-09-15 20:16:00
911	54	17	5	5	60.00	3	2026-09-15 15:05:00
912	54	18	4	3	60.00	3	2026-09-15 17:34:00
913	54	19	6	6	60.00	3	2026-09-15 15:41:00
914	54	21	4	2	60.00	3	2026-09-15 19:31:00
915	54	22	3	2	60.00	3	2026-09-15 16:44:00
916	55	1	3	4	60.00	3	2026-09-16 18:01:00
917	55	2	3	4	60.00	3	2026-09-16 16:57:00
918	55	5	4	3	60.00	3	2026-09-16 19:22:00
919	55	6	5	5	60.00	3	2026-09-16 16:46:00
920	55	7	3	3	60.00	3	2026-09-16 18:14:00
921	55	8	5	4	60.00	3	2026-09-16 20:53:00
922	55	9	3	3	60.00	3	2026-09-16 19:45:00
923	55	10	3	3	60.00	3	2026-09-16 20:30:00
924	55	11	11	10	60.00	3	2026-09-16 15:18:00
925	55	12	4	5	60.00	3	2026-09-16 15:11:00
926	55	13	8	7	60.00	3	2026-09-16 20:26:00
927	55	14	4	4	60.00	3	2026-09-16 15:35:00
928	55	15	5	6	60.00	3	2026-09-16 16:43:00
929	55	16	3	3	60.00	3	2026-09-16 14:51:00
930	55	17	6	5	60.00	3	2026-09-16 15:07:00
931	55	18	4	4	60.00	3	2026-09-16 20:22:00
932	55	19	7	6	60.00	3	2026-09-16 16:57:00
933	55	21	4	4	60.00	3	2026-09-16 18:42:00
934	55	22	1	3	60.00	3	2026-09-16 20:29:00
935	56	2	3	3	60.00	3	2026-09-17 19:51:00
936	56	4	3	4	60.00	3	2026-09-17 16:25:00
937	56	5	3	4	60.00	3	2026-09-17 17:48:00
938	56	7	4	3	60.00	3	2026-09-17 14:40:00
939	56	8	5	5	60.00	3	2026-09-17 16:26:00
940	56	9	4	3	60.00	3	2026-09-17 20:19:00
941	56	10	3	3	60.00	3	2026-09-17 14:52:00
942	56	11	10	11	60.00	3	2026-09-17 19:25:00
943	56	12	6	4	60.00	3	2026-09-17 18:50:00
944	56	13	8	8	60.00	3	2026-09-17 20:50:00
945	56	14	4	4	60.00	3	2026-09-17 14:02:00
946	56	15	5	5	60.00	3	2026-09-17 18:34:00
947	56	16	3	3	60.00	3	2026-09-17 16:33:00
948	56	17	5	6	60.00	3	2026-09-17 14:56:00
949	56	18	4	4	60.00	3	2026-09-17 20:49:00
950	56	19	7	7	60.00	3	2026-09-17 14:46:00
951	56	21	4	4	60.00	3	2026-09-17 16:07:00
952	56	22	2	1	60.00	3	2026-09-17 17:19:00
953	57	1	2	3	60.00	3	2026-09-18 19:26:00
954	57	2	3	3	60.00	3	2026-09-18 17:45:00
955	57	5	4	3	60.00	3	2026-09-18 14:44:00
956	57	6	5	5	60.00	3	2026-09-18 18:23:00
957	57	7	2	4	60.00	3	2026-09-18 14:07:00
958	57	8	5	5	60.00	3	2026-09-18 15:07:00
959	57	10	2	3	60.00	3	2026-09-18 14:50:00
960	57	11	9	10	60.00	3	2026-09-18 14:59:00
961	57	13	7	8	60.00	3	2026-09-18 14:07:00
962	57	14	4	4	60.00	3	2026-09-18 17:30:00
963	57	15	5	5	60.00	3	2026-09-18 20:24:00
964	57	16	3	3	60.00	3	2026-09-18 15:48:00
965	57	17	4	5	60.00	3	2026-09-18 19:28:00
966	57	18	4	4	60.00	3	2026-09-18 20:39:00
967	57	19	6	7	60.00	3	2026-09-18 17:21:00
968	58	2	3	3	60.00	2	2026-09-19 15:11:00
969	58	4	3	3	60.00	2	2026-09-19 17:43:00
970	58	5	3	4	60.00	2	2026-09-19 15:01:00
971	58	6	5	5	60.00	2	2026-09-19 16:09:00
972	58	7	2	2	60.00	2	2026-09-19 20:57:00
973	58	8	5	5	60.00	2	2026-09-19 18:15:00
974	58	9	2	4	60.00	2	2026-09-19 14:17:00
975	58	10	2	2	60.00	2	2026-09-19 14:30:00
976	58	11	10	9	60.00	2	2026-09-19 16:35:00
977	58	12	5	6	60.00	2	2026-09-19 20:35:00
978	58	13	9	7	60.00	2	2026-09-19 17:28:00
979	58	14	4	4	60.00	2	2026-09-19 20:09:00
980	58	16	3	3	60.00	2	2026-09-19 17:58:00
981	58	17	4	4	60.00	2	2026-09-19 20:39:00
982	58	19	5	6	60.00	2	2026-09-19 16:38:00
983	58	21	3	4	60.00	2	2026-09-19 20:40:00
984	58	22	2	2	60.00	2	2026-09-19 14:10:00
985	59	2	4	3	60.00	3	2026-09-20 16:24:00
986	59	4	3	3	60.00	3	2026-09-20 14:29:00
987	59	5	3	3	60.00	3	2026-09-20 15:47:00
988	59	6	5	5	60.00	3	2026-09-20 15:05:00
989	59	7	3	2	60.00	3	2026-09-20 15:31:00
990	59	8	3	5	60.00	3	2026-09-20 19:45:00
991	59	9	2	2	60.00	3	2026-09-20 14:55:00
992	59	10	3	2	60.00	3	2026-09-20 18:12:00
993	59	11	11	10	60.00	3	2026-09-20 18:11:00
994	59	12	5	5	60.00	3	2026-09-20 15:16:00
995	59	15	5	5	60.00	3	2026-09-20 15:54:00
996	59	17	6	4	60.00	3	2026-09-20 18:16:00
997	59	19	5	5	60.00	3	2026-09-20 19:43:00
998	59	21	3	3	60.00	3	2026-09-20 17:54:00
999	59	22	3	2	60.00	3	2026-09-20 17:31:00
1000	60	1	2	2	60.00	3	2026-09-21 14:39:00
1001	60	2	4	4	60.00	3	2026-09-21 20:42:00
1002	60	4	2	3	60.00	3	2026-09-21 20:27:00
1003	60	5	3	3	60.00	3	2026-09-21 19:43:00
1004	60	6	5	5	60.00	3	2026-09-21 18:12:00
1005	60	7	3	3	60.00	3	2026-09-21 18:50:00
1006	60	9	4	2	60.00	3	2026-09-21 16:22:00
1007	60	10	2	3	60.00	3	2026-09-21 15:15:00
1008	60	11	10	11	60.00	3	2026-09-21 16:37:00
1009	60	13	8	9	60.00	3	2026-09-21 18:56:00
1010	60	14	3	4	60.00	3	2026-09-21 16:38:00
1011	60	15	5	5	60.00	3	2026-09-21 18:37:00
1012	60	16	2	3	60.00	3	2026-09-21 18:52:00
1013	60	18	4	4	60.00	3	2026-09-21 15:40:00
1014	60	19	6	5	60.00	3	2026-09-21 15:42:00
1015	60	21	2	3	60.00	3	2026-09-21 18:44:00
1016	60	22	2	3	60.00	3	2026-09-21 18:19:00
1017	61	1	2	2	60.00	3	2026-09-22 19:15:00
1018	61	2	4	4	60.00	3	2026-09-22 15:54:00
1019	61	4	3	2	60.00	3	2026-09-22 15:03:00
1020	61	5	3	3	60.00	3	2026-09-22 20:32:00
1021	61	7	3	3	60.00	3	2026-09-22 20:30:00
1022	61	8	4	3	60.00	3	2026-09-22 18:24:00
1023	61	9	4	4	60.00	3	2026-09-22 16:31:00
1024	61	10	3	2	60.00	3	2026-09-22 18:44:00
1025	61	12	6	5	60.00	3	2026-09-22 17:40:00
1026	61	13	8	8	60.00	3	2026-09-22 15:14:00
1027	61	14	4	3	60.00	3	2026-09-22 17:13:00
1028	61	16	2	2	60.00	3	2026-09-22 16:35:00
1029	61	17	5	6	60.00	3	2026-09-22 17:33:00
1030	61	18	3	4	60.00	3	2026-09-22 18:39:00
1031	61	19	5	6	60.00	3	2026-09-22 17:23:00
1032	61	21	2	2	60.00	3	2026-09-22 14:11:00
1033	61	22	2	2	60.00	3	2026-09-22 16:57:00
1034	62	23	3	2	55.00	3	2026-07-24 20:05:00
1035	62	24	3	3	55.00	3	2026-07-24 17:28:00
1036	62	25	2	0	55.00	3	2026-07-24 20:08:00
1037	62	26	4	3	55.00	3	2026-07-24 20:42:00
1038	62	27	7	6	55.00	3	2026-07-24 19:48:00
1039	62	28	6	5	55.00	3	2026-07-24 16:37:00
1040	62	29	10	10	55.00	3	2026-07-24 16:36:00
1041	62	30	6	4	55.00	3	2026-07-24 20:25:00
1042	62	31	7	7	55.00	3	2026-07-24 18:24:00
1043	62	32	4	3	55.00	3	2026-07-24 19:57:00
1044	62	33	4	4	55.00	3	2026-07-24 14:52:00
1045	62	34	4	4	55.00	3	2026-07-24 14:58:00
1046	62	35	6	5	55.00	3	2026-07-24 19:33:00
1047	62	36	5	5	55.00	3	2026-07-24 15:20:00
1048	62	37	5	5	55.00	3	2026-07-24 15:34:00
1049	62	38	7	7	55.00	3	2026-07-24 15:55:00
1050	62	39	2	2	55.00	3	2026-07-24 18:36:00
1051	62	40	6	4	55.00	3	2026-07-24 19:29:00
1052	62	41	3	2	55.00	3	2026-07-24 14:52:00
1053	62	42	7	6	55.00	3	2026-07-24 18:56:00
1054	63	23	4	3	55.00	2	2026-07-26 16:07:00
1055	63	24	3	3	55.00	2	2026-07-26 17:29:00
1056	63	25	2	2	55.00	2	2026-07-26 19:28:00
1057	63	26	4	4	55.00	2	2026-07-26 15:53:00
1058	63	27	8	7	55.00	2	2026-07-26 14:34:00
1059	63	28	5	6	55.00	2	2026-07-26 19:17:00
1060	63	29	10	10	55.00	2	2026-07-26 19:02:00
1061	63	30	4	6	55.00	2	2026-07-26 19:03:00
1062	63	31	8	7	55.00	2	2026-07-26 17:44:00
1063	63	32	3	4	55.00	2	2026-07-26 14:49:00
1064	63	33	3	4	55.00	2	2026-07-26 16:58:00
1065	63	34	3	4	55.00	2	2026-07-26 14:00:00
1066	63	35	6	6	55.00	2	2026-07-26 15:56:00
1067	63	36	4	5	55.00	2	2026-07-26 19:10:00
1068	63	37	5	5	55.00	2	2026-07-26 16:35:00
1069	63	38	9	7	55.00	2	2026-07-26 17:27:00
1070	63	39	3	2	55.00	2	2026-07-26 16:11:00
1071	63	40	5	6	55.00	2	2026-07-26 17:13:00
1072	63	41	3	3	55.00	2	2026-07-26 19:39:00
1073	63	42	6	7	55.00	2	2026-07-26 17:19:00
1074	64	23	5	4	55.00	3	2026-07-28 14:03:00
1075	64	24	4	3	55.00	3	2026-07-28 15:24:00
1076	64	25	3	2	55.00	3	2026-07-28 17:47:00
1077	64	26	4	4	55.00	3	2026-07-28 19:50:00
1078	64	27	7	8	55.00	3	2026-07-28 19:52:00
1079	64	28	5	5	55.00	3	2026-07-28 16:15:00
1080	64	29	10	10	55.00	3	2026-07-28 20:43:00
1081	64	30	4	4	55.00	3	2026-07-28 18:20:00
1082	64	31	8	8	55.00	3	2026-07-28 20:31:00
1083	64	32	3	3	55.00	3	2026-07-28 15:08:00
1084	64	33	3	3	55.00	3	2026-07-28 15:32:00
1085	64	34	4	3	55.00	3	2026-07-28 15:46:00
1086	64	35	7	6	55.00	3	2026-07-28 15:19:00
1087	64	36	4	4	55.00	3	2026-07-28 16:55:00
1088	64	37	5	5	55.00	3	2026-07-28 17:24:00
1089	64	38	9	9	55.00	3	2026-07-28 18:47:00
1090	64	39	2	3	55.00	3	2026-07-28 14:48:00
1091	64	41	3	3	55.00	3	2026-07-28 18:34:00
1092	64	42	6	6	55.00	3	2026-07-28 17:29:00
1093	65	23	3	5	55.00	3	2026-07-30 17:47:00
1094	65	24	4	4	55.00	3	2026-07-30 19:45:00
1095	65	25	2	3	55.00	3	2026-07-30 16:38:00
1096	65	26	4	4	55.00	3	2026-07-30 15:38:00
1097	65	27	8	7	55.00	3	2026-07-30 14:07:00
1098	65	28	4	5	55.00	3	2026-07-30 17:45:00
1099	65	30	5	4	55.00	3	2026-07-30 17:10:00
1100	65	31	8	8	55.00	3	2026-07-30 18:34:00
1101	65	32	3	3	55.00	3	2026-07-30 19:26:00
1102	65	35	7	7	55.00	3	2026-07-30 20:51:00
1103	65	36	4	4	55.00	3	2026-07-30 19:25:00
1104	65	37	5	5	55.00	3	2026-07-30 20:31:00
1105	65	38	7	9	55.00	3	2026-07-30 18:26:00
1106	65	39	3	2	55.00	3	2026-07-30 15:23:00
1107	65	40	4	5	55.00	3	2026-07-30 15:32:00
1108	65	41	3	3	55.00	3	2026-07-30 15:12:00
1109	65	42	6	6	55.00	3	2026-07-30 16:57:00
1110	66	25	2	2	55.00	2	2026-08-01 17:55:00
1111	66	26	4	4	55.00	2	2026-08-01 14:38:00
1112	66	27	8	8	55.00	2	2026-08-01 16:28:00
1113	66	28	4	4	55.00	2	2026-08-01 18:26:00
1114	66	29	10	10	55.00	2	2026-08-01 14:40:00
1115	66	30	5	5	55.00	2	2026-08-01 19:28:00
1116	66	31	9	8	55.00	2	2026-08-01 20:05:00
1117	66	34	4	4	55.00	2	2026-08-01 19:24:00
1118	66	35	6	7	55.00	2	2026-08-01 20:33:00
1119	66	36	5	4	55.00	2	2026-08-01 14:08:00
1120	66	37	6	5	55.00	2	2026-08-01 20:29:00
1121	66	38	8	7	55.00	2	2026-08-01 17:42:00
1122	66	39	3	3	55.00	2	2026-08-01 20:42:00
1123	66	40	5	4	55.00	2	2026-08-01 15:59:00
1124	66	42	6	6	55.00	2	2026-08-01 19:16:00
1125	67	23	3	3	55.00	2	2026-08-03 15:38:00
1126	67	24	4	4	55.00	2	2026-08-03 18:20:00
1127	67	26	5	4	55.00	2	2026-08-03 17:40:00
1128	67	27	7	8	55.00	2	2026-08-03 14:51:00
1129	67	28	5	4	55.00	2	2026-08-03 20:46:00
1130	67	29	10	10	55.00	2	2026-08-03 20:49:00
1131	67	30	4	5	55.00	2	2026-08-03 16:52:00
1132	67	31	8	9	55.00	2	2026-08-03 18:25:00
1133	67	32	3	3	55.00	2	2026-08-03 20:25:00
1134	67	33	3	3	55.00	2	2026-08-03 16:44:00
1135	67	34	5	4	55.00	2	2026-08-03 17:06:00
1136	67	35	7	6	55.00	2	2026-08-03 20:51:00
1137	67	37	5	6	55.00	2	2026-08-03 18:08:00
1138	67	38	8	8	55.00	2	2026-08-03 15:13:00
1139	67	39	3	3	55.00	2	2026-08-03 16:46:00
1140	67	40	5	5	55.00	2	2026-08-03 17:27:00
1141	67	41	3	3	55.00	2	2026-08-03 14:22:00
1142	67	42	6	6	55.00	2	2026-08-03 14:32:00
1143	68	23	5	3	55.00	3	2026-08-05 18:45:00
1144	68	24	4	4	55.00	3	2026-08-05 19:57:00
1145	68	26	4	5	55.00	3	2026-08-05 18:28:00
1146	68	27	8	7	55.00	3	2026-08-05 18:13:00
1147	68	28	5	5	55.00	3	2026-08-05 20:48:00
1148	68	30	5	4	55.00	3	2026-08-05 18:10:00
1149	68	32	3	3	55.00	3	2026-08-05 14:33:00
1150	68	33	4	3	55.00	3	2026-08-05 17:08:00
1151	68	34	5	5	55.00	3	2026-08-05 16:38:00
1152	68	35	6	7	55.00	3	2026-08-05 19:52:00
1153	68	36	4	5	55.00	3	2026-08-05 16:54:00
1154	68	38	8	8	55.00	3	2026-08-05 18:22:00
1155	68	39	2	3	55.00	3	2026-08-05 14:35:00
1156	68	40	5	5	55.00	3	2026-08-05 17:29:00
1157	68	41	2	3	55.00	3	2026-08-05 19:09:00
1158	68	42	6	6	55.00	3	2026-08-05 19:44:00
1159	69	23	4	5	55.00	3	2026-08-07 14:43:00
1160	69	24	4	4	55.00	3	2026-08-07 15:24:00
1161	69	25	2	2	55.00	3	2026-08-07 19:49:00
1162	69	26	3	4	55.00	3	2026-08-07 15:28:00
1163	69	27	9	8	55.00	3	2026-08-07 16:17:00
1164	69	28	5	5	55.00	3	2026-08-07 16:40:00
1165	69	30	5	5	55.00	3	2026-08-07 20:05:00
1166	69	31	8	8	55.00	3	2026-08-07 14:10:00
1167	69	32	3	3	55.00	3	2026-08-07 18:59:00
1168	69	35	7	6	55.00	3	2026-08-07 19:08:00
1169	69	36	5	4	55.00	3	2026-08-07 19:07:00
1170	69	37	5	5	55.00	3	2026-08-07 19:27:00
1171	69	38	8	8	55.00	3	2026-08-07 19:42:00
1172	69	39	4	2	55.00	3	2026-08-07 19:38:00
1173	69	40	5	5	55.00	3	2026-08-07 19:59:00
1174	69	41	3	2	55.00	3	2026-08-07 15:04:00
1175	69	42	6	6	55.00	3	2026-08-07 14:27:00
1176	70	23	3	4	55.00	3	2026-08-09 15:08:00
1177	70	24	4	4	55.00	3	2026-08-09 20:45:00
1178	70	25	2	2	55.00	3	2026-08-09 15:25:00
1179	70	26	4	3	55.00	3	2026-08-09 15:42:00
1180	70	27	8	9	55.00	3	2026-08-09 14:26:00
1181	70	28	5	5	55.00	3	2026-08-09 16:48:00
1182	70	30	4	5	55.00	3	2026-08-09 15:07:00
1183	70	31	8	8	55.00	3	2026-08-09 15:22:00
1184	70	32	3	3	55.00	3	2026-08-09 14:43:00
1185	70	33	4	4	55.00	3	2026-08-09 19:00:00
1186	70	34	3	5	55.00	3	2026-08-09 14:48:00
1187	70	35	7	7	55.00	3	2026-08-09 15:15:00
1188	70	36	4	5	55.00	3	2026-08-09 19:15:00
1189	70	37	4	5	55.00	3	2026-08-09 19:50:00
1190	70	38	9	8	55.00	3	2026-08-09 18:11:00
1191	70	40	5	5	55.00	3	2026-08-09 15:07:00
1192	70	41	3	3	55.00	3	2026-08-09 15:27:00
1193	70	42	6	6	55.00	3	2026-08-09 17:26:00
1194	71	23	4	3	55.00	2	2026-08-11 17:35:00
1195	71	25	3	2	55.00	2	2026-08-11 16:57:00
1196	71	26	4	4	55.00	2	2026-08-11 17:04:00
1197	71	27	9	8	55.00	2	2026-08-11 20:01:00
1198	71	28	5	5	55.00	2	2026-08-11 16:02:00
1199	71	29	10	10	55.00	2	2026-08-11 19:52:00
1200	71	30	6	4	55.00	2	2026-08-11 14:10:00
1201	71	31	9	8	55.00	2	2026-08-11 20:24:00
1202	71	32	3	3	55.00	2	2026-08-11 14:10:00
1203	71	33	3	4	55.00	2	2026-08-11 20:32:00
1204	71	34	5	3	55.00	2	2026-08-11 16:19:00
1205	71	35	6	7	55.00	2	2026-08-11 18:07:00
1206	71	36	4	4	55.00	2	2026-08-11 16:02:00
1207	71	38	8	9	55.00	2	2026-08-11 16:55:00
1208	71	39	3	4	55.00	2	2026-08-11 20:13:00
1209	71	40	5	5	55.00	2	2026-08-11 19:38:00
1210	71	41	4	3	55.00	2	2026-08-11 16:46:00
1211	72	23	4	4	55.00	2	2026-08-13 14:52:00
1212	72	24	4	4	55.00	2	2026-08-13 15:15:00
1213	72	25	3	3	55.00	2	2026-08-13 14:50:00
1214	72	27	8	9	55.00	2	2026-08-13 20:45:00
1215	72	28	6	5	55.00	2	2026-08-13 17:52:00
1216	72	29	10	10	55.00	2	2026-08-13 15:03:00
1217	72	30	6	6	55.00	2	2026-08-13 14:01:00
1218	72	31	8	9	55.00	2	2026-08-13 14:32:00
1219	72	32	3	3	55.00	2	2026-08-13 15:01:00
1220	72	33	3	3	55.00	2	2026-08-13 19:18:00
1221	72	35	6	6	55.00	2	2026-08-13 17:10:00
1222	72	36	4	4	55.00	2	2026-08-13 16:04:00
1223	72	37	5	4	55.00	2	2026-08-13 14:38:00
1224	72	38	8	8	55.00	2	2026-08-13 18:11:00
1225	72	39	3	3	55.00	2	2026-08-13 18:52:00
1226	72	41	2	4	55.00	2	2026-08-13 19:23:00
1227	72	42	6	6	55.00	2	2026-08-13 20:00:00
1228	73	23	4	4	55.00	2	2026-08-15 16:00:00
1229	73	25	1	3	55.00	2	2026-08-15 15:58:00
1230	73	27	8	8	55.00	2	2026-08-15 16:29:00
1231	73	31	8	8	55.00	2	2026-08-15 14:47:00
1232	73	33	2	3	55.00	2	2026-08-15 19:01:00
1233	73	34	4	5	55.00	2	2026-08-15 19:06:00
1234	73	35	7	6	55.00	2	2026-08-15 20:10:00
1235	73	36	4	4	55.00	2	2026-08-15 15:04:00
1236	73	37	4	5	55.00	2	2026-08-15 15:48:00
1237	73	38	9	8	55.00	2	2026-08-15 19:19:00
1238	73	39	2	3	55.00	2	2026-08-15 20:41:00
1239	73	40	5	5	55.00	2	2026-08-15 14:56:00
1240	73	41	3	2	55.00	2	2026-08-15 18:10:00
1241	73	42	5	6	55.00	2	2026-08-15 18:45:00
1242	74	23	3	4	55.00	2	2026-08-17 19:22:00
1243	74	24	4	4	55.00	2	2026-08-17 16:26:00
1244	74	25	3	1	55.00	2	2026-08-17 20:49:00
1245	74	26	3	4	55.00	2	2026-08-17 17:37:00
1246	74	27	8	8	55.00	2	2026-08-17 15:43:00
1247	74	29	10	10	55.00	2	2026-08-17 15:51:00
1248	74	30	5	6	55.00	2	2026-08-17 18:33:00
1249	74	31	9	8	55.00	2	2026-08-17 20:21:00
1250	74	32	3	3	55.00	2	2026-08-17 16:39:00
1251	74	33	2	2	55.00	2	2026-08-17 15:13:00
1252	74	34	4	4	55.00	2	2026-08-17 18:40:00
1253	74	35	6	7	55.00	2	2026-08-17 15:49:00
1254	74	36	4	4	55.00	2	2026-08-17 17:06:00
1255	74	37	5	4	55.00	2	2026-08-17 15:04:00
1256	74	38	8	9	55.00	2	2026-08-17 14:11:00
1257	74	39	2	2	55.00	2	2026-08-17 16:48:00
1258	74	40	5	5	55.00	2	2026-08-17 14:36:00
1259	74	41	3	3	55.00	2	2026-08-17 17:26:00
1260	75	23	3	3	55.00	2	2026-08-19 15:40:00
1261	75	24	5	4	55.00	2	2026-08-19 20:24:00
1262	75	25	1	3	55.00	2	2026-08-19 17:13:00
1263	75	28	5	6	55.00	2	2026-08-19 16:40:00
1264	75	29	10	10	55.00	2	2026-08-19 17:05:00
1265	75	30	4	5	55.00	2	2026-08-19 18:13:00
1266	75	31	8	9	55.00	2	2026-08-19 14:57:00
1267	75	32	3	3	55.00	2	2026-08-19 15:12:00
1268	75	33	2	2	55.00	2	2026-08-19 18:44:00
1269	75	35	7	6	55.00	2	2026-08-19 17:52:00
1270	75	36	5	4	55.00	2	2026-08-19 15:04:00
1271	75	37	5	5	55.00	2	2026-08-19 16:42:00
1272	75	39	3	2	55.00	2	2026-08-19 14:09:00
1273	75	41	3	3	55.00	2	2026-08-19 14:50:00
1274	75	42	7	5	55.00	2	2026-08-19 19:00:00
1275	76	23	3	3	55.00	2	2026-08-21 16:54:00
1276	76	24	4	5	55.00	2	2026-08-21 19:39:00
1277	76	26	4	3	55.00	2	2026-08-21 20:53:00
1278	76	27	9	8	55.00	2	2026-08-21 17:06:00
1279	76	28	6	5	55.00	2	2026-08-21 14:40:00
1280	76	29	10	10	55.00	2	2026-08-21 19:18:00
1281	76	30	4	4	55.00	2	2026-08-21 18:24:00
1282	76	33	2	2	55.00	2	2026-08-21 17:58:00
1283	76	34	3	4	55.00	2	2026-08-21 14:23:00
1284	76	35	6	7	55.00	2	2026-08-21 19:16:00
1285	76	38	8	8	55.00	2	2026-08-21 17:02:00
1286	76	39	3	3	55.00	2	2026-08-21 20:52:00
1287	76	40	5	5	55.00	2	2026-08-21 16:10:00
1288	76	42	5	7	55.00	2	2026-08-21 15:39:00
1289	77	23	4	3	55.00	2	2026-08-23 19:01:00
1290	77	24	4	4	55.00	2	2026-08-23 14:29:00
1291	77	25	2	1	55.00	2	2026-08-23 16:16:00
1292	77	26	3	4	55.00	2	2026-08-23 20:23:00
1293	77	27	8	9	55.00	2	2026-08-23 17:50:00
1294	77	28	5	6	55.00	2	2026-08-23 15:43:00
1295	77	30	4	4	55.00	2	2026-08-23 20:10:00
1296	77	31	8	8	55.00	2	2026-08-23 19:36:00
1297	77	33	3	2	55.00	2	2026-08-23 16:30:00
1298	77	34	4	3	55.00	2	2026-08-23 15:33:00
1299	77	36	4	5	55.00	2	2026-08-23 18:01:00
1300	77	37	5	5	55.00	2	2026-08-23 20:23:00
1301	77	38	8	8	55.00	2	2026-08-23 15:14:00
1302	77	39	3	3	55.00	2	2026-08-23 16:17:00
1303	77	41	4	3	55.00	2	2026-08-23 19:18:00
1304	77	42	5	5	55.00	2	2026-08-23 18:25:00
1305	78	23	5	4	55.00	3	2026-08-25 20:20:00
1306	78	24	3	4	55.00	3	2026-08-25 16:38:00
1307	78	25	3	2	55.00	3	2026-08-25 16:45:00
1308	78	28	4	5	55.00	3	2026-08-25 19:48:00
1309	78	29	10	10	55.00	3	2026-08-25 15:03:00
1310	78	30	5	4	55.00	3	2026-08-25 17:07:00
1311	78	31	8	8	55.00	3	2026-08-25 18:24:00
1312	78	32	3	3	55.00	3	2026-08-25 19:50:00
1313	78	35	5	6	55.00	3	2026-08-25 14:57:00
1314	78	36	4	4	55.00	3	2026-08-25 19:01:00
1315	78	37	4	5	55.00	3	2026-08-25 19:19:00
1316	78	38	7	8	55.00	3	2026-08-25 14:35:00
1317	78	39	3	3	55.00	3	2026-08-25 17:19:00
1318	78	40	5	5	55.00	3	2026-08-25 20:23:00
1319	78	41	3	4	55.00	3	2026-08-25 14:52:00
1320	78	42	6	5	55.00	3	2026-08-25 20:44:00
1321	79	23	4	5	55.00	3	2026-08-27 16:13:00
1322	79	24	5	3	55.00	3	2026-08-27 20:20:00
1323	79	25	1	3	55.00	3	2026-08-27 19:09:00
1324	79	26	4	3	55.00	3	2026-08-27 15:58:00
1325	79	29	9	10	55.00	3	2026-08-27 15:04:00
1326	79	30	5	5	55.00	3	2026-08-27 20:36:00
1327	79	31	8	8	55.00	3	2026-08-27 19:07:00
1328	79	33	3	3	55.00	3	2026-08-27 17:42:00
1329	79	34	4	4	55.00	3	2026-08-27 18:05:00
1330	79	35	5	5	55.00	3	2026-08-27 18:27:00
1331	79	36	4	4	55.00	3	2026-08-27 16:06:00
1332	79	37	4	4	55.00	3	2026-08-27 15:18:00
1333	79	38	8	7	55.00	3	2026-08-27 18:38:00
1334	79	39	3	3	55.00	3	2026-08-27 19:15:00
1335	79	40	5	5	55.00	3	2026-08-27 14:36:00
1336	79	41	3	3	55.00	3	2026-08-27 16:14:00
1337	79	42	5	6	55.00	3	2026-08-27 17:25:00
1338	80	23	4	4	55.00	3	2026-08-29 16:45:00
1339	80	24	5	5	55.00	3	2026-08-29 17:07:00
1340	80	25	2	1	55.00	3	2026-08-29 15:26:00
1341	80	26	4	4	55.00	3	2026-08-29 16:31:00
1342	80	27	7	8	55.00	3	2026-08-29 16:13:00
1343	80	28	4	4	55.00	3	2026-08-29 19:06:00
1344	80	30	4	5	55.00	3	2026-08-29 18:11:00
1345	80	31	8	8	55.00	3	2026-08-29 17:37:00
1346	80	33	3	3	55.00	3	2026-08-29 18:33:00
1347	80	34	4	4	55.00	3	2026-08-29 17:50:00
1348	80	36	4	4	55.00	3	2026-08-29 14:00:00
1349	80	37	4	4	55.00	3	2026-08-29 19:09:00
1350	80	38	9	8	55.00	3	2026-08-29 19:10:00
1351	80	39	3	3	55.00	3	2026-08-29 14:29:00
1352	80	40	6	5	55.00	3	2026-08-29 14:03:00
1353	80	41	3	3	55.00	3	2026-08-29 19:53:00
1354	80	42	6	5	55.00	3	2026-08-29 16:50:00
1355	81	23	3	4	55.00	3	2026-08-31 17:01:00
1356	81	24	3	5	55.00	3	2026-08-31 14:48:00
1357	81	26	5	4	55.00	3	2026-08-31 18:23:00
1358	81	27	9	7	55.00	3	2026-08-31 16:03:00
1359	81	28	4	4	55.00	3	2026-08-31 19:00:00
1360	81	29	11	9	55.00	3	2026-08-31 17:53:00
1361	81	30	5	4	55.00	3	2026-08-31 16:38:00
1362	81	31	7	8	55.00	3	2026-08-31 19:21:00
1363	81	32	4	3	55.00	3	2026-08-31 19:32:00
1364	81	33	3	3	55.00	3	2026-08-31 18:09:00
1365	81	35	6	5	55.00	3	2026-08-31 16:40:00
1366	81	37	4	4	55.00	3	2026-08-31 18:44:00
1367	81	38	8	9	55.00	3	2026-08-31 18:56:00
1368	81	39	3	3	55.00	3	2026-08-31 14:30:00
1369	81	40	4	6	55.00	3	2026-08-31 14:59:00
1370	81	41	3	3	55.00	3	2026-08-31 20:15:00
1371	81	42	7	6	55.00	3	2026-08-31 19:28:00
1372	82	23	4	3	55.00	3	2026-09-02 19:09:00
1373	82	24	4	3	55.00	3	2026-09-02 17:45:00
1374	82	25	2	2	55.00	3	2026-09-02 17:04:00
1375	82	26	3	5	55.00	3	2026-09-02 17:38:00
1376	82	27	9	9	55.00	3	2026-09-02 20:42:00
1377	82	28	5	4	55.00	3	2026-09-02 18:37:00
1378	82	29	9	11	55.00	3	2026-09-02 14:02:00
1379	82	30	5	5	55.00	3	2026-09-02 14:42:00
1380	82	32	3	4	55.00	3	2026-09-02 20:51:00
1381	82	33	3	3	55.00	3	2026-09-02 15:46:00
1382	82	34	3	4	55.00	3	2026-09-02 14:03:00
1383	82	35	6	6	55.00	3	2026-09-02 17:48:00
1384	82	36	4	4	55.00	3	2026-09-02 15:20:00
1385	82	37	5	4	55.00	3	2026-09-02 19:36:00
1386	82	38	7	8	55.00	3	2026-09-02 17:43:00
1387	82	39	3	3	55.00	3	2026-09-02 17:52:00
1388	82	40	5	4	55.00	3	2026-09-02 18:01:00
1389	82	41	3	3	55.00	3	2026-09-02 14:51:00
1390	82	42	5	7	55.00	3	2026-09-02 18:34:00
1391	83	23	4	4	55.00	2	2026-09-04 20:36:00
1392	83	24	4	4	55.00	2	2026-09-04 16:04:00
1393	83	25	3	2	55.00	2	2026-09-04 14:56:00
1394	83	27	8	9	55.00	2	2026-09-04 14:02:00
1395	83	28	5	5	55.00	2	2026-09-04 17:30:00
1396	83	29	10	9	55.00	2	2026-09-04 14:59:00
1397	83	30	5	5	55.00	2	2026-09-04 18:38:00
1398	83	31	8	7	55.00	2	2026-09-04 18:30:00
1399	83	32	3	3	55.00	2	2026-09-04 17:44:00
1400	83	33	2	3	55.00	2	2026-09-04 14:57:00
1401	83	35	6	6	55.00	2	2026-09-04 17:58:00
1402	83	36	5	4	55.00	2	2026-09-04 14:14:00
1403	83	37	6	5	55.00	2	2026-09-04 18:02:00
1404	83	38	8	7	55.00	2	2026-09-04 20:03:00
1405	83	39	3	3	55.00	2	2026-09-04 16:02:00
1406	83	40	5	5	55.00	2	2026-09-04 16:08:00
1407	83	41	3	3	55.00	2	2026-09-04 19:04:00
1408	84	23	3	4	55.00	2	2026-09-06 15:42:00
1409	84	24	4	4	55.00	2	2026-09-06 14:34:00
1410	84	27	8	8	55.00	2	2026-09-06 20:58:00
1411	84	28	5	5	55.00	2	2026-09-06 20:01:00
1412	84	29	9	10	55.00	2	2026-09-06 20:27:00
1413	84	31	8	8	55.00	2	2026-09-06 18:24:00
1414	84	33	4	2	55.00	2	2026-09-06 17:27:00
1415	84	34	5	3	55.00	2	2026-09-06 16:10:00
1416	84	35	6	6	55.00	2	2026-09-06 15:58:00
1417	84	36	4	5	55.00	2	2026-09-06 14:15:00
1418	84	37	6	6	55.00	2	2026-09-06 17:02:00
1419	84	38	8	8	55.00	2	2026-09-06 20:41:00
1420	84	39	3	3	55.00	2	2026-09-06 16:36:00
1421	84	40	5	5	55.00	2	2026-09-06 17:29:00
1422	84	41	3	3	55.00	2	2026-09-06 16:30:00
1423	84	42	5	5	55.00	2	2026-09-06 14:37:00
1424	85	24	5	4	55.00	3	2026-09-08 14:42:00
1425	85	25	2	3	55.00	3	2026-09-08 14:59:00
1426	85	26	5	3	55.00	3	2026-09-08 19:35:00
1427	85	27	8	8	55.00	3	2026-09-08 20:56:00
1428	85	28	4	5	55.00	3	2026-09-08 19:33:00
1429	85	29	10	9	55.00	3	2026-09-08 20:36:00
1430	85	30	5	5	55.00	3	2026-09-08 20:49:00
1431	85	31	8	8	55.00	3	2026-09-08 19:07:00
1432	85	32	2	3	55.00	3	2026-09-08 16:05:00
1433	85	33	3	4	55.00	3	2026-09-08 19:30:00
1434	85	34	3	5	55.00	3	2026-09-08 15:36:00
1435	85	37	4	6	55.00	3	2026-09-08 19:37:00
1436	85	38	8	8	55.00	3	2026-09-08 16:20:00
1437	85	39	4	3	55.00	3	2026-09-08 15:36:00
1438	85	41	3	3	55.00	3	2026-09-08 17:00:00
1439	85	42	7	5	55.00	3	2026-09-08 19:59:00
1440	86	24	4	5	55.00	2	2026-09-10 19:41:00
1441	86	25	2	2	55.00	2	2026-09-10 18:46:00
1442	86	27	8	8	55.00	2	2026-09-10 17:21:00
1443	86	28	6	4	55.00	2	2026-09-10 18:32:00
1444	86	29	10	10	55.00	2	2026-09-10 17:20:00
1445	86	31	8	8	55.00	2	2026-09-10 17:33:00
1446	86	33	3	3	55.00	2	2026-09-10 16:10:00
1447	86	34	3	3	55.00	2	2026-09-10 15:56:00
1448	86	36	5	4	55.00	2	2026-09-10 20:06:00
1449	86	37	5	4	55.00	2	2026-09-10 14:13:00
1450	86	38	8	8	55.00	2	2026-09-10 14:38:00
1451	86	40	5	5	55.00	2	2026-09-10 14:31:00
1452	86	41	3	3	55.00	2	2026-09-10 16:36:00
1453	86	42	6	7	55.00	2	2026-09-10 20:29:00
1454	87	23	4	3	55.00	2	2026-09-12 17:35:00
1455	87	24	4	4	55.00	2	2026-09-12 17:44:00
1456	87	25	3	2	55.00	2	2026-09-12 15:40:00
1457	87	26	4	5	55.00	2	2026-09-12 16:53:00
1458	87	27	7	8	55.00	2	2026-09-12 17:50:00
1459	87	28	6	6	55.00	2	2026-09-12 17:18:00
1460	87	29	10	10	55.00	2	2026-09-12 17:28:00
1461	87	30	5	5	55.00	2	2026-09-12 15:29:00
1462	87	31	8	8	55.00	2	2026-09-12 19:25:00
1463	87	32	2	2	55.00	2	2026-09-12 20:51:00
1464	87	33	3	3	55.00	2	2026-09-12 14:18:00
1465	87	34	3	3	55.00	2	2026-09-12 14:35:00
1466	87	35	6	6	55.00	2	2026-09-12 17:25:00
1467	87	36	4	5	55.00	2	2026-09-12 14:17:00
1468	87	37	5	5	55.00	2	2026-09-12 16:28:00
1469	87	38	8	8	55.00	2	2026-09-12 18:13:00
1470	87	39	4	4	55.00	2	2026-09-12 18:21:00
1471	87	40	5	5	55.00	2	2026-09-12 20:24:00
1472	87	41	3	3	55.00	2	2026-09-12 20:49:00
1473	87	42	7	6	55.00	2	2026-09-12 15:23:00
1474	88	23	5	4	55.00	2	2026-09-14 20:25:00
1475	88	24	4	4	55.00	2	2026-09-14 20:20:00
1476	88	25	2	3	55.00	2	2026-09-14 16:29:00
1477	88	26	5	4	55.00	2	2026-09-14 17:24:00
1478	88	27	7	7	55.00	2	2026-09-14 18:17:00
1479	88	29	10	10	55.00	2	2026-09-14 17:01:00
1480	88	30	5	5	55.00	2	2026-09-14 20:34:00
1481	88	31	9	8	55.00	2	2026-09-14 14:25:00
1482	88	32	2	2	55.00	2	2026-09-14 18:06:00
1483	88	33	3	3	55.00	2	2026-09-14 14:35:00
1484	88	35	6	6	55.00	2	2026-09-14 14:09:00
1485	88	36	5	4	55.00	2	2026-09-14 19:53:00
1486	88	37	4	5	55.00	2	2026-09-14 16:26:00
1487	88	38	8	8	55.00	2	2026-09-14 14:20:00
1488	88	39	3	4	55.00	2	2026-09-14 16:44:00
1489	88	40	4	5	55.00	2	2026-09-14 18:31:00
1490	88	41	3	3	55.00	2	2026-09-14 17:45:00
1491	88	42	6	7	55.00	2	2026-09-14 14:27:00
1492	89	23	5	5	55.00	2	2026-09-16 17:21:00
1493	89	24	5	4	55.00	2	2026-09-16 15:04:00
1494	89	25	2	2	55.00	2	2026-09-16 16:40:00
1495	89	26	4	5	55.00	2	2026-09-16 20:58:00
1496	89	27	8	7	55.00	2	2026-09-16 16:39:00
1497	89	29	10	10	55.00	2	2026-09-16 14:37:00
1498	89	30	5	5	55.00	2	2026-09-16 15:16:00
1499	89	31	9	9	55.00	2	2026-09-16 18:41:00
1500	89	32	4	2	55.00	2	2026-09-16 18:17:00
1501	89	33	4	3	55.00	2	2026-09-16 19:58:00
1502	89	34	4	3	55.00	2	2026-09-16 15:05:00
1503	89	35	6	6	55.00	2	2026-09-16 15:30:00
1504	89	36	4	5	55.00	2	2026-09-16 15:32:00
1505	89	37	4	4	55.00	2	2026-09-16 16:19:00
1506	89	38	9	8	55.00	2	2026-09-16 17:24:00
1507	89	39	3	3	55.00	2	2026-09-16 16:53:00
1508	89	40	6	4	55.00	2	2026-09-16 20:13:00
1509	89	42	6	6	55.00	2	2026-09-16 20:27:00
1510	90	24	3	5	55.00	2	2026-09-18 18:40:00
1511	90	25	3	2	55.00	2	2026-09-18 20:06:00
1512	90	26	4	4	55.00	2	2026-09-18 19:47:00
1513	90	28	5	6	55.00	2	2026-09-18 14:28:00
1514	90	29	10	10	55.00	2	2026-09-18 20:34:00
1515	90	31	8	9	55.00	2	2026-09-18 16:53:00
1516	90	34	5	4	55.00	2	2026-09-18 19:23:00
1517	90	36	4	4	55.00	2	2026-09-18 14:12:00
1518	90	37	5	4	55.00	2	2026-09-18 14:11:00
1519	90	38	8	9	55.00	2	2026-09-18 19:32:00
1520	90	39	3	3	55.00	2	2026-09-18 16:17:00
1521	90	40	4	6	55.00	2	2026-09-18 18:53:00
1522	90	41	2	3	55.00	2	2026-09-18 14:07:00
1523	90	42	6	6	55.00	2	2026-09-18 15:20:00
1524	91	23	5	5	55.00	2	2026-09-20 17:09:00
1525	91	24	3	3	55.00	2	2026-09-20 16:41:00
1526	91	25	2	3	55.00	2	2026-09-20 16:44:00
1527	91	26	4	4	55.00	2	2026-09-20 14:32:00
1528	91	27	7	8	55.00	2	2026-09-20 16:02:00
1529	91	28	5	5	55.00	2	2026-09-20 17:08:00
1530	91	29	11	10	55.00	2	2026-09-20 17:42:00
1531	91	30	5	5	55.00	2	2026-09-20 19:22:00
1532	91	31	7	8	55.00	2	2026-09-20 17:21:00
1533	91	33	3	4	55.00	2	2026-09-20 16:10:00
1534	91	34	4	5	55.00	2	2026-09-20 17:51:00
1535	91	35	5	6	55.00	2	2026-09-20 19:25:00
1536	91	36	4	4	55.00	2	2026-09-20 18:21:00
1537	91	37	5	5	55.00	2	2026-09-20 15:48:00
1538	91	39	2	3	55.00	2	2026-09-20 20:17:00
1539	91	40	5	4	55.00	2	2026-09-20 15:32:00
1540	91	41	4	2	55.00	2	2026-09-20 19:33:00
1541	92	23	5	5	55.00	3	2026-09-22 20:00:00
1542	92	24	4	3	55.00	3	2026-09-22 19:14:00
1543	92	25	2	2	55.00	3	2026-09-22 16:27:00
1544	92	26	4	4	55.00	3	2026-09-22 17:09:00
1545	92	27	7	7	55.00	3	2026-09-22 14:16:00
1546	92	28	5	5	55.00	3	2026-09-22 17:43:00
1547	92	29	10	11	55.00	3	2026-09-22 16:43:00
1548	92	30	4	5	55.00	3	2026-09-22 20:51:00
1549	92	31	9	7	55.00	3	2026-09-22 18:24:00
1550	92	32	2	4	55.00	3	2026-09-22 17:49:00
1551	92	33	3	3	55.00	3	2026-09-22 18:51:00
1552	92	34	4	4	55.00	3	2026-09-22 20:30:00
1553	92	35	6	5	55.00	3	2026-09-22 14:50:00
1554	92	36	3	4	55.00	3	2026-09-22 20:43:00
1555	92	37	6	5	55.00	3	2026-09-22 16:12:00
1556	92	38	7	8	55.00	3	2026-09-22 17:03:00
1557	92	39	2	2	55.00	3	2026-09-22 17:23:00
1558	92	40	5	5	55.00	3	2026-09-22 16:27:00
1559	92	41	3	4	55.00	3	2026-09-22 18:17:00
1560	92	42	6	6	55.00	3	2026-09-22 17:20:00
1561	93	43	5	4	70.00	2	2026-07-24 18:30:00
1562	93	45	5	4	70.00	2	2026-07-24 18:42:00
1563	93	46	4	2	70.00	2	2026-07-24 16:17:00
1564	93	47	2	0	70.00	2	2026-07-24 15:17:00
1565	93	48	4	2	70.00	2	2026-07-24 16:06:00
1566	93	49	3	3	70.00	2	2026-07-24 14:39:00
1567	93	50	3	1	70.00	2	2026-07-24 17:40:00
1568	93	51	1	0	70.00	2	2026-07-24 14:21:00
1569	93	52	10	9	70.00	2	2026-07-24 15:29:00
1570	93	53	4	2	70.00	2	2026-07-24 15:43:00
1571	93	54	3	3	70.00	2	2026-07-24 19:31:00
1572	93	55	5	3	70.00	2	2026-07-24 18:23:00
1573	93	56	2	0	70.00	2	2026-07-24 17:01:00
1574	93	57	5	5	70.00	2	2026-07-24 18:22:00
1575	93	58	3	2	70.00	2	2026-07-24 18:47:00
1576	93	59	5	5	70.00	2	2026-07-24 17:38:00
1577	93	60	4	4	70.00	2	2026-07-24 15:07:00
1578	94	43	4	5	70.00	2	2026-07-28 19:05:00
1579	94	44	9	7	70.00	2	2026-07-28 17:35:00
1580	94	45	5	5	70.00	2	2026-07-28 17:23:00
1581	94	46	3	4	70.00	2	2026-07-28 19:58:00
1582	94	47	3	2	70.00	2	2026-07-28 14:13:00
1583	94	48	4	4	70.00	2	2026-07-28 17:15:00
1584	94	50	4	3	70.00	2	2026-07-28 20:38:00
1585	94	53	3	4	70.00	2	2026-07-28 14:47:00
1586	94	54	3	3	70.00	2	2026-07-28 17:55:00
1587	94	55	5	5	70.00	2	2026-07-28 19:34:00
1588	94	56	4	2	70.00	2	2026-07-28 19:01:00
1589	94	57	4	5	70.00	2	2026-07-28 16:51:00
1590	94	58	3	3	70.00	2	2026-07-28 16:25:00
1591	94	59	3	5	70.00	2	2026-07-28 17:50:00
1592	94	60	5	4	70.00	2	2026-07-28 20:52:00
1593	95	43	5	4	70.00	3	2026-08-01 18:40:00
1594	95	44	8	9	70.00	3	2026-08-01 15:47:00
1595	95	45	6	5	70.00	3	2026-08-01 16:54:00
1596	95	46	4	3	70.00	3	2026-08-01 20:13:00
1597	95	47	3	3	70.00	3	2026-08-01 16:23:00
1598	95	48	4	4	70.00	3	2026-08-01 17:30:00
1599	95	49	3	3	70.00	3	2026-08-01 19:09:00
1600	95	50	5	4	70.00	3	2026-08-01 16:24:00
1601	95	51	2	1	70.00	3	2026-08-01 20:33:00
1602	95	52	9	10	70.00	3	2026-08-01 14:42:00
1603	95	53	3	3	70.00	3	2026-08-01 15:14:00
1604	95	54	2	3	70.00	3	2026-08-01 19:12:00
1605	95	55	5	5	70.00	3	2026-08-01 20:47:00
1606	95	56	4	4	70.00	3	2026-08-01 15:47:00
1607	95	57	3	4	70.00	3	2026-08-01 19:06:00
1608	95	58	3	3	70.00	3	2026-08-01 18:34:00
1609	95	59	4	3	70.00	3	2026-08-01 20:03:00
1610	95	60	5	5	70.00	3	2026-08-01 16:51:00
1611	96	43	4	5	70.00	3	2026-08-05 19:11:00
1612	96	44	8	8	70.00	3	2026-08-05 19:19:00
1613	96	45	5	6	70.00	3	2026-08-05 16:43:00
1614	96	46	3	4	70.00	3	2026-08-05 14:48:00
1615	96	47	3	3	70.00	3	2026-08-05 18:30:00
1616	96	48	2	4	70.00	3	2026-08-05 19:19:00
1617	96	50	5	5	70.00	3	2026-08-05 20:11:00
1618	96	51	2	2	70.00	3	2026-08-05 15:19:00
1619	96	52	11	9	70.00	3	2026-08-05 17:06:00
1620	96	54	2	2	70.00	3	2026-08-05 16:10:00
1621	96	55	5	5	70.00	3	2026-08-05 20:10:00
1622	96	56	4	4	70.00	3	2026-08-05 17:41:00
1623	96	57	4	3	70.00	3	2026-08-05 15:59:00
1624	96	59	4	4	70.00	3	2026-08-05 15:19:00
1625	96	60	5	5	70.00	3	2026-08-05 17:19:00
1626	97	43	6	4	70.00	3	2026-08-09 18:24:00
1627	97	44	8	8	70.00	3	2026-08-09 16:34:00
1628	97	46	4	3	70.00	3	2026-08-09 19:04:00
1629	97	47	2	3	70.00	3	2026-08-09 20:09:00
1630	97	48	4	2	70.00	3	2026-08-09 15:35:00
1631	97	49	4	3	70.00	3	2026-08-09 18:48:00
1632	97	50	4	5	70.00	3	2026-08-09 19:01:00
1633	97	51	2	2	70.00	3	2026-08-09 20:23:00
1634	97	52	10	11	70.00	3	2026-08-09 15:20:00
1635	97	53	3	3	70.00	3	2026-08-09 15:43:00
1636	97	54	3	2	70.00	3	2026-08-09 19:59:00
1637	97	55	4	5	70.00	3	2026-08-09 17:25:00
1638	97	56	4	4	70.00	3	2026-08-09 14:58:00
1639	97	57	5	4	70.00	3	2026-08-09 17:02:00
1640	97	59	5	4	70.00	3	2026-08-09 17:18:00
1641	97	60	5	5	70.00	3	2026-08-09 18:05:00
1642	98	43	6	6	70.00	2	2026-08-13 16:57:00
1643	98	45	5	5	70.00	2	2026-08-13 15:19:00
1644	98	46	5	4	70.00	2	2026-08-13 20:02:00
1645	98	47	3	2	70.00	2	2026-08-13 16:55:00
1646	98	48	3	4	70.00	2	2026-08-13 15:19:00
1647	98	50	4	4	70.00	2	2026-08-13 20:22:00
1648	98	53	2	3	70.00	2	2026-08-13 14:28:00
1649	98	55	5	4	70.00	2	2026-08-13 17:28:00
1650	98	56	2	4	70.00	2	2026-08-13 18:52:00
1651	98	58	4	3	70.00	2	2026-08-13 19:33:00
1652	98	59	4	5	70.00	2	2026-08-13 17:47:00
1653	98	60	5	5	70.00	2	2026-08-13 17:12:00
1654	99	43	6	6	70.00	2	2026-08-17 19:33:00
1655	99	44	8	8	70.00	2	2026-08-17 15:05:00
1656	99	45	4	5	70.00	2	2026-08-17 17:26:00
1657	99	46	4	5	70.00	2	2026-08-17 20:38:00
1658	99	47	2	3	70.00	2	2026-08-17 17:57:00
1659	99	48	4	3	70.00	2	2026-08-17 16:39:00
1660	99	49	2	4	70.00	2	2026-08-17 19:53:00
1661	99	50	4	4	70.00	2	2026-08-17 18:08:00
1662	99	51	2	2	70.00	2	2026-08-17 19:06:00
1663	99	52	11	10	70.00	2	2026-08-17 14:15:00
1664	99	53	3	2	70.00	2	2026-08-17 16:45:00
1665	99	54	3	3	70.00	2	2026-08-17 18:36:00
1666	99	55	5	5	70.00	2	2026-08-17 16:27:00
1667	99	56	3	2	70.00	2	2026-08-17 19:57:00
1668	99	57	4	5	70.00	2	2026-08-17 15:00:00
1669	99	58	3	4	70.00	2	2026-08-17 15:25:00
1670	99	59	3	4	70.00	2	2026-08-17 20:22:00
1671	100	43	5	6	70.00	2	2026-08-21 15:55:00
1672	100	44	9	8	70.00	2	2026-08-21 14:55:00
1673	100	45	6	4	70.00	2	2026-08-21 15:09:00
1674	100	46	4	4	70.00	2	2026-08-21 15:46:00
1675	100	47	3	2	70.00	2	2026-08-21 18:55:00
1676	100	48	4	4	70.00	2	2026-08-21 16:34:00
1677	100	50	4	4	70.00	2	2026-08-21 15:06:00
1678	100	51	3	2	70.00	2	2026-08-21 15:53:00
1679	100	52	11	11	70.00	2	2026-08-21 18:27:00
1680	100	53	2	3	70.00	2	2026-08-21 16:24:00
1681	100	56	3	3	70.00	2	2026-08-21 19:19:00
1682	100	57	5	4	70.00	2	2026-08-21 19:19:00
1683	100	58	4	3	70.00	2	2026-08-21 14:03:00
1684	100	59	3	3	70.00	2	2026-08-21 20:10:00
1685	100	60	5	5	70.00	2	2026-08-21 17:50:00
1686	101	44	7	9	70.00	2	2026-08-25 17:03:00
1687	101	46	4	4	70.00	2	2026-08-25 16:40:00
1688	101	47	3	3	70.00	2	2026-08-25 16:05:00
1689	101	48	2	4	70.00	2	2026-08-25 15:37:00
1690	101	49	3	2	70.00	2	2026-08-25 14:49:00
1691	101	50	5	4	70.00	2	2026-08-25 20:36:00
1692	101	51	1	3	70.00	2	2026-08-25 14:38:00
1693	101	52	10	11	70.00	2	2026-08-25 18:06:00
1694	101	53	3	2	70.00	2	2026-08-25 18:43:00
1695	101	54	1	3	70.00	2	2026-08-25 19:47:00
1696	101	55	4	5	70.00	2	2026-08-25 20:29:00
1697	101	56	2	3	70.00	2	2026-08-25 20:51:00
1698	101	57	4	5	70.00	2	2026-08-25 15:36:00
1699	101	58	3	4	70.00	2	2026-08-25 14:18:00
1700	101	59	3	3	70.00	2	2026-08-25 20:57:00
1701	101	60	5	5	70.00	2	2026-08-25 16:15:00
1702	102	43	5	5	70.00	2	2026-08-29 18:44:00
1703	102	44	9	7	70.00	2	2026-08-29 18:11:00
1704	102	45	5	6	70.00	2	2026-08-29 14:05:00
1705	102	47	3	3	70.00	2	2026-08-29 15:45:00
1706	102	48	3	2	70.00	2	2026-08-29 17:06:00
1707	102	49	3	3	70.00	2	2026-08-29 18:36:00
1708	102	50	4	5	70.00	2	2026-08-29 17:52:00
1709	102	51	2	1	70.00	2	2026-08-29 14:31:00
1710	102	52	10	10	70.00	2	2026-08-29 15:56:00
1711	102	53	3	3	70.00	2	2026-08-29 15:00:00
1712	102	56	2	2	70.00	2	2026-08-29 17:35:00
1713	102	57	3	4	70.00	2	2026-08-29 15:54:00
1714	102	58	4	3	70.00	2	2026-08-29 17:47:00
1715	102	59	4	3	70.00	2	2026-08-29 20:51:00
1716	102	60	5	5	70.00	2	2026-08-29 16:34:00
1717	103	43	6	5	70.00	2	2026-09-02 16:55:00
1718	103	44	8	9	70.00	2	2026-09-02 18:07:00
1719	103	45	5	5	70.00	2	2026-09-02 18:26:00
1720	103	46	4	4	70.00	2	2026-09-02 18:49:00
1721	103	47	3	3	70.00	2	2026-09-02 14:41:00
1722	103	48	3	3	70.00	2	2026-09-02 14:06:00
1723	103	49	2	3	70.00	2	2026-09-02 20:26:00
1724	103	50	4	4	70.00	2	2026-09-02 15:06:00
1725	103	51	1	2	70.00	2	2026-09-02 16:31:00
1726	103	52	10	10	70.00	2	2026-09-02 15:22:00
1727	103	53	3	3	70.00	2	2026-09-02 17:48:00
1728	103	54	3	1	70.00	2	2026-09-02 14:35:00
1729	103	55	5	4	70.00	2	2026-09-02 14:33:00
1730	103	56	3	2	70.00	2	2026-09-02 14:51:00
1731	103	57	4	3	70.00	2	2026-09-02 15:12:00
1732	103	58	4	4	70.00	2	2026-09-02 15:22:00
1733	103	59	4	4	70.00	2	2026-09-02 18:23:00
1734	104	44	9	8	70.00	3	2026-09-06 18:25:00
1735	104	45	5	5	70.00	3	2026-09-06 16:08:00
1736	104	46	3	4	70.00	3	2026-09-06 17:27:00
1737	104	47	2	3	70.00	3	2026-09-06 14:20:00
1738	104	48	3	3	70.00	3	2026-09-06 17:50:00
1739	104	49	3	2	70.00	3	2026-09-06 18:53:00
1740	104	51	3	1	70.00	3	2026-09-06 19:57:00
1741	104	52	10	10	70.00	3	2026-09-06 19:03:00
1742	104	53	3	3	70.00	3	2026-09-06 17:12:00
1743	104	54	1	3	70.00	3	2026-09-06 19:32:00
1744	104	55	5	5	70.00	3	2026-09-06 19:44:00
1745	104	56	2	3	70.00	3	2026-09-06 15:57:00
1746	104	57	4	4	70.00	3	2026-09-06 17:13:00
1747	104	58	3	4	70.00	3	2026-09-06 17:13:00
1748	104	59	4	4	70.00	3	2026-09-06 14:57:00
1749	104	60	5	5	70.00	3	2026-09-06 15:24:00
1750	105	43	5	6	70.00	2	2026-09-10 14:10:00
1751	105	44	8	9	70.00	2	2026-09-10 18:20:00
1752	105	45	4	5	70.00	2	2026-09-10 16:34:00
1753	105	47	3	2	70.00	2	2026-09-10 17:52:00
1754	105	48	3	3	70.00	2	2026-09-10 18:54:00
1755	105	49	3	3	70.00	2	2026-09-10 17:30:00
1756	105	50	3	4	70.00	2	2026-09-10 15:05:00
1757	105	51	2	3	70.00	2	2026-09-10 17:39:00
1758	105	52	9	10	70.00	2	2026-09-10 18:49:00
1759	105	54	2	1	70.00	2	2026-09-10 20:13:00
1760	105	55	5	5	70.00	2	2026-09-10 15:21:00
1761	105	56	3	2	70.00	2	2026-09-10 16:29:00
1762	105	57	3	4	70.00	2	2026-09-10 17:09:00
1763	105	58	3	3	70.00	2	2026-09-10 15:40:00
1764	105	59	3	4	70.00	2	2026-09-10 14:55:00
1765	105	60	6	5	70.00	2	2026-09-10 18:18:00
1766	106	45	5	4	70.00	3	2026-09-14 17:51:00
1767	106	46	3	3	70.00	3	2026-09-14 19:56:00
1768	106	47	2	3	70.00	3	2026-09-14 15:53:00
1769	106	48	2	3	70.00	3	2026-09-14 17:56:00
1770	106	49	2	3	70.00	3	2026-09-14 17:29:00
1771	106	50	3	3	70.00	3	2026-09-14 15:46:00
1772	106	51	2	2	70.00	3	2026-09-14 18:12:00
1773	106	52	11	9	70.00	3	2026-09-14 16:57:00
1774	106	54	2	2	70.00	3	2026-09-14 19:19:00
1775	106	55	5	5	70.00	3	2026-09-14 18:41:00
1776	106	59	4	3	70.00	3	2026-09-14 15:21:00
1777	106	60	4	6	70.00	3	2026-09-14 18:27:00
1778	107	43	5	5	70.00	3	2026-09-18 16:19:00
1779	107	44	8	8	70.00	3	2026-09-18 15:26:00
1780	107	46	5	3	70.00	3	2026-09-18 18:40:00
1781	107	48	3	2	70.00	3	2026-09-18 14:42:00
1782	107	50	4	3	70.00	3	2026-09-18 15:56:00
1783	107	51	2	2	70.00	3	2026-09-18 20:01:00
1784	107	53	2	3	70.00	3	2026-09-18 18:36:00
1785	107	57	4	3	70.00	3	2026-09-18 14:56:00
1786	107	58	4	3	70.00	3	2026-09-18 16:43:00
1787	107	59	4	4	70.00	3	2026-09-18 19:20:00
1788	107	60	5	4	70.00	3	2026-09-18 16:38:00
1789	108	43	5	5	70.00	3	2026-09-22 20:59:00
1790	108	44	8	8	70.00	3	2026-09-22 16:24:00
1791	108	45	4	5	70.00	3	2026-09-22 14:44:00
1792	108	46	4	5	70.00	3	2026-09-22 16:51:00
1793	108	48	3	3	70.00	3	2026-09-22 15:22:00
1794	108	49	2	2	70.00	3	2026-09-22 16:17:00
1795	108	50	4	4	70.00	3	2026-09-22 20:42:00
1796	108	53	3	2	70.00	3	2026-09-22 20:48:00
1797	108	54	2	2	70.00	3	2026-09-22 14:09:00
1798	108	55	5	5	70.00	3	2026-09-22 20:04:00
1799	108	56	3	3	70.00	3	2026-09-22 20:58:00
1800	108	57	3	4	70.00	3	2026-09-22 19:55:00
1801	108	58	4	4	70.00	3	2026-09-22 14:03:00
1802	108	59	4	4	70.00	3	2026-09-22 15:05:00
1803	108	60	4	5	70.00	3	2026-09-22 20:43:00
1804	109	47	10	8	70.00	2	2026-12-13 11:52:54.495909
\.


--
-- Data for Name: employee; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.employee (employee_id, name, salary, username, password_hash) FROM stdin;
1	Qadeer	5000	usr_qdr	\N
2	Minahil	70000	usr_mina	\N
3	Hashim	85000	usr_hshm	\N
5	Sarmad	65000	usr_srmd	\N
6	Fateh	100000	master_fateh	\N
4	Ali	5000	usr_ayii	\N
\.


--
-- Data for Name: employee_role; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.employee_role (employee_id, role_id) FROM stdin;
1	2
1	4
2	2
2	1
3	1
4	3
6	5
\.


--
-- Data for Name: payment; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.payment (payment_id, customer_id, amount, method, paid_at, entered_by) FROM stdin;
1	19	420.00	online	2026-07-26 17:48:00	2
2	21	180.00	bank_transfer	2026-07-25 17:07:00	2
3	9	300.00	online	2026-07-26 13:47:00	2
4	11	1200.00	bank_transfer	2026-07-26 12:44:00	3
5	13	450.00	cash	2026-07-26 16:09:00	2
6	17	600.00	bank_transfer	2026-07-27 13:31:00	2
7	18	180.00	cash	2026-07-27 10:57:00	3
8	6	450.00	cash	2026-07-28 16:54:00	3
9	7	180.00	cash	2026-07-26 17:23:00	3
10	11	600.00	cash	2026-07-28 15:58:00	2
11	18	300.00	cash	2026-07-27 11:06:00	2
12	21	240.00	online	2026-07-28 18:26:00	2
13	4	480.00	online	2026-07-27 12:17:00	3
14	11	600.00	bank_transfer	2026-07-29 13:27:00	3
15	4	180.00	online	2026-07-30 14:02:00	2
16	7	300.00	cash	2026-07-28 14:18:00	3
17	8	1200.00	cash	2026-07-28 16:34:00	2
18	12	810.00	cash	2026-07-28 17:58:00	2
19	18	300.00	cash	2026-07-30 17:53:00	3
20	19	360.00	cash	2026-07-30 16:33:00	2
21	9	540.00	online	2026-07-30 14:46:00	2
22	12	1110.00	bank_transfer	2026-07-31 16:08:00	2
23	4	180.00	online	2026-07-30 16:05:00	3
24	5	780.00	cash	2026-08-01 15:50:00	2
25	6	1110.00	online	2026-08-01 12:48:00	3
26	8	540.00	cash	2026-07-30 18:46:00	3
27	9	180.00	cash	2026-07-30 13:26:00	3
28	10	540.00	cash	2026-08-01 10:40:00	2
29	14	1380.00	online	2026-07-30 11:33:00	3
30	15	1500.00	online	2026-08-01 18:01:00	3
31	17	1200.00	cash	2026-08-01 10:22:00	2
32	1	1380.00	cash	2026-08-01 11:36:00	2
33	6	300.00	online	2026-08-01 18:24:00	2
34	14	150.00	cash	2026-08-02 17:05:00	3
35	22	240.00	online	2026-07-31 15:32:00	2
36	2	1620.00	cash	2026-08-01 15:38:00	2
37	9	420.00	online	2026-08-02 13:29:00	2
38	11	3060.00	cash	2026-08-02 19:26:00	2
39	17	360.00	bank_transfer	2026-08-02 17:56:00	3
40	19	1860.00	cash	2026-08-01 13:37:00	3
41	21	840.00	online	2026-08-03 17:18:00	2
42	6	540.00	cash	2026-08-03 17:33:00	3
43	8	420.00	cash	2026-08-03 14:39:00	3
44	9	120.00	online	2026-08-02 14:49:00	3
45	4	660.00	cash	2026-08-03 17:20:00	2
46	5	780.00	cash	2026-08-04 15:19:00	2
47	8	660.00	cash	2026-08-03 16:43:00	3
48	13	2145.00	cash	2026-08-04 19:23:00	3
49	5	180.00	online	2026-08-05 19:43:00	2
50	6	660.00	cash	2026-08-06 13:48:00	2
51	7	600.00	cash	2026-08-06 19:20:00	3
52	8	120.00	bank_transfer	2026-08-06 13:26:00	3
53	13	2145.00	online	2026-08-04 15:41:00	3
54	17	600.00	online	2026-08-05 13:54:00	2
55	2	330.00	cash	2026-08-05 16:08:00	2
56	4	420.00	cash	2026-08-06 15:03:00	3
57	6	300.00	cash	2026-08-05 18:46:00	3
58	13	210.00	online	2026-08-05 13:39:00	3
59	22	660.00	online	2026-08-07 10:05:00	3
60	2	450.00	cash	2026-08-07 10:18:00	3
61	5	210.00	bank_transfer	2026-08-06 19:33:00	2
62	7	1020.00	cash	2026-08-06 11:10:00	3
63	17	600.00	cash	2026-08-08 16:51:00	3
64	1	390.00	cash	2026-08-08 15:29:00	2
65	5	165.00	cash	2026-08-07 14:02:00	2
66	6	660.00	cash	2026-08-07 13:33:00	2
67	13	1230.00	cash	2026-08-09 19:56:00	2
68	16	1800.00	cash	2026-08-09 11:36:00	2
69	21	900.00	online	2026-08-08 18:40:00	3
70	1	285.00	cash	2026-08-10 19:44:00	3
71	13	210.00	cash	2026-08-10 14:54:00	2
72	14	795.00	cash	2026-08-08 14:55:00	2
73	16	60.00	cash	2026-08-08 16:31:00	2
74	2	210.00	cash	2026-08-11 19:00:00	2
75	7	420.00	online	2026-08-09 11:57:00	2
76	8	1080.00	online	2026-08-10 16:20:00	2
77	9	960.00	cash	2026-08-11 19:46:00	3
78	19	1410.00	bank_transfer	2026-08-10 16:07:00	2
79	12	1290.00	cash	2026-08-10 14:49:00	2
80	15	1350.00	cash	2026-08-10 13:02:00	3
81	18	1440.00	cash	2026-08-12 16:14:00	3
82	19	885.00	cash	2026-08-10 19:23:00	2
83	1	705.00	online	2026-08-13 11:09:00	2
84	2	390.00	cash	2026-08-13 15:49:00	2
85	8	240.00	cash	2026-08-13 19:02:00	2
86	11	4260.00	cash	2026-08-13 10:43:00	3
87	14	1515.00	cash	2026-08-13 18:15:00	2
88	17	1620.00	online	2026-08-11 12:12:00	3
89	2	90.00	bank_transfer	2026-08-13 18:19:00	2
90	5	945.00	cash	2026-08-14 17:00:00	3
91	7	180.00	online	2026-08-13 10:01:00	2
92	17	300.00	cash	2026-08-12 16:50:00	3
93	19	802.50	online	2026-08-14 15:14:00	2
94	1	90.00	cash	2026-08-13 15:13:00	2
95	9	720.00	online	2026-08-14 12:03:00	3
96	10	2340.00	online	2026-08-15 19:30:00	2
97	11	1260.00	online	2026-08-13 17:54:00	2
98	16	540.00	cash	2026-08-14 15:11:00	3
99	17	300.00	cash	2026-08-14 19:03:00	2
100	21	1140.00	online	2026-08-15 13:35:00	2
101	1	90.00	online	2026-08-16 16:02:00	3
102	5	240.00	bank_transfer	2026-08-15 10:21:00	3
103	11	600.00	online	2026-08-15 14:46:00	3
104	13	2070.00	bank_transfer	2026-08-15 17:48:00	3
105	18	2160.00	online	2026-08-14 18:56:00	2
106	19	581.25	cash	2026-08-14 13:02:00	3
107	22	900.00	cash	2026-08-15 17:32:00	3
108	2	165.00	online	2026-08-15 15:46:00	2
109	10	300.00	online	2026-08-16 11:30:00	2
110	18	240.00	bank_transfer	2026-08-16 15:23:00	3
111	22	120.00	online	2026-08-17 19:04:00	3
112	5	180.00	bank_transfer	2026-08-17 10:14:00	2
113	7	270.00	online	2026-08-16 11:23:00	2
114	13	960.00	online	2026-08-16 11:26:00	3
115	17	600.00	online	2026-08-17 16:42:00	2
116	4	2040.00	online	2026-08-17 17:58:00	3
117	5	360.00	cash	2026-08-18 15:00:00	2
118	11	1740.00	cash	2026-08-18 16:09:00	2
119	12	1395.00	online	2026-08-18 17:55:00	2
120	13	480.00	cash	2026-08-18 10:32:00	2
121	18	420.00	online	2026-08-17 17:28:00	3
122	19	1661.25	online	2026-08-17 16:26:00	2
123	22	180.00	online	2026-08-19 14:56:00	2
124	1	480.00	bank_transfer	2026-08-20 14:53:00	3
125	6	2520.00	cash	2026-08-19 12:45:00	2
126	10	240.00	cash	2026-08-20 16:43:00	3
127	13	540.00	cash	2026-08-18 10:12:00	3
128	15	3210.00	cash	2026-08-18 14:13:00	2
129	2	705.00	cash	2026-08-21 19:58:00	2
130	18	300.00	cash	2026-08-21 11:06:00	2
131	6	300.00	online	2026-08-20 11:11:00	2
132	13	960.00	online	2026-08-21 15:22:00	2
133	15	600.00	cash	2026-08-20 15:31:00	3
134	19	720.00	online	2026-08-21 12:00:00	3
135	21	1200.00	online	2026-08-21 14:53:00	3
136	22	90.00	bank_transfer	2026-08-21 17:22:00	3
137	16	840.00	cash	2026-08-23 14:13:00	2
138	17	600.00	online	2026-08-21 13:26:00	3
139	13	960.00	online	2026-08-23 13:00:00	2
140	15	660.00	online	2026-08-24 15:26:00	3
141	16	120.00	online	2026-08-23 18:27:00	3
142	22	450.00	online	2026-08-22 15:35:00	3
143	5	1020.00	cash	2026-08-25 19:16:00	3
144	14	2460.00	cash	2026-08-25 13:43:00	2
145	2	450.00	online	2026-08-25 10:11:00	3
146	15	300.00	cash	2026-08-26 11:28:00	3
147	4	1080.00	online	2026-08-25 18:53:00	2
148	5	180.00	bank_transfer	2026-08-26 17:29:00	3
149	7	945.00	online	2026-08-27 19:29:00	3
150	18	720.00	online	2026-08-26 14:30:00	2
151	4	120.00	cash	2026-08-27 10:55:00	2
152	6	1740.00	cash	2026-08-27 19:07:00	3
153	8	3120.00	online	2026-08-27 19:09:00	3
154	10	1320.00	online	2026-08-27 10:03:00	3
155	14	660.00	bank_transfer	2026-08-28 15:51:00	3
156	16	420.00	online	2026-08-27 10:31:00	3
157	2	690.00	cash	2026-08-29 18:26:00	2
158	10	120.00	online	2026-08-29 15:42:00	2
159	1	1380.00	cash	2026-08-30 10:35:00	3
160	10	360.00	online	2026-08-30 19:47:00	2
161	11	6780.00	cash	2026-08-30 19:05:00	2
162	17	2160.00	bank_transfer	2026-08-30 17:39:00	2
163	21	1320.00	cash	2026-08-30 11:07:00	2
164	22	780.00	cash	2026-08-29 10:21:00	2
165	8	240.00	online	2026-08-31 13:55:00	2
166	12	2197.50	bank_transfer	2026-08-29 19:58:00	2
167	16	180.00	bank_transfer	2026-08-31 10:48:00	3
168	2	660.00	cash	2026-09-01 17:05:00	2
169	4	840.00	bank_transfer	2026-09-01 12:25:00	3
170	6	1260.00	bank_transfer	2026-08-30 17:05:00	3
171	10	90.00	cash	2026-09-01 17:40:00	3
172	11	300.00	online	2026-09-01 19:10:00	3
173	13	3480.00	cash	2026-09-01 12:10:00	2
174	14	420.00	cash	2026-08-31 17:18:00	2
175	15	2040.00	cash	2026-09-01 14:00:00	3
176	22	300.00	cash	2026-08-31 11:38:00	2
177	2	240.00	cash	2026-08-31 15:22:00	2
178	4	180.00	cash	2026-08-31 14:19:00	3
179	6	360.00	cash	2026-09-02 19:01:00	2
180	7	892.50	bank_transfer	2026-09-01 17:51:00	2
181	8	780.00	bank_transfer	2026-09-03 17:03:00	2
182	9	1320.00	cash	2026-09-02 10:05:00	3
183	18	900.00	online	2026-09-01 17:36:00	2
184	19	1830.00	online	2026-09-01 17:19:00	3
185	11	1980.00	bank_transfer	2026-09-03 12:54:00	3
186	12	1548.75	bank_transfer	2026-09-02 18:52:00	3
187	13	1020.00	cash	2026-09-03 19:25:00	3
188	17	1560.00	cash	2026-09-04 16:53:00	3
189	19	1095.00	online	2026-09-02 10:04:00	2
190	21	330.00	online	2026-09-02 11:08:00	3
191	1	660.00	bank_transfer	2026-09-03 11:38:00	2
192	7	686.25	cash	2026-09-03 18:55:00	2
193	9	1500.00	bank_transfer	2026-09-03 17:48:00	3
194	12	1788.75	online	2026-09-03 19:46:00	3
195	13	540.00	online	2026-09-03 12:29:00	3
196	19	1515.00	cash	2026-09-04 12:33:00	3
197	21	285.00	cash	2026-09-05 15:33:00	2
198	22	600.00	cash	2026-09-04 19:58:00	3
199	2	720.00	online	2026-09-05 17:01:00	3
200	4	480.00	bank_transfer	2026-09-06 16:17:00	2
201	17	150.00	online	2026-09-05 11:36:00	3
202	21	202.50	online	2026-09-05 18:54:00	3
203	1	360.00	cash	2026-09-07 15:35:00	2
204	5	1620.00	online	2026-09-07 16:49:00	2
205	6	1260.00	cash	2026-09-05 11:45:00	3
206	11	660.00	online	2026-09-06 13:11:00	2
207	15	750.00	cash	2026-09-06 10:35:00	2
208	16	300.00	bank_transfer	2026-09-07 15:55:00	2
209	19	600.00	cash	2026-09-05 17:31:00	2
210	21	191.25	cash	2026-09-06 14:13:00	3
211	5	180.00	cash	2026-09-08 16:13:00	2
212	7	613.12	cash	2026-09-08 14:10:00	3
213	10	1470.00	online	2026-09-08 16:11:00	3
214	13	960.00	cash	2026-09-08 15:33:00	2
215	19	420.00	online	2026-09-07 10:32:00	3
216	22	180.00	online	2026-09-07 15:11:00	2
217	8	1500.00	cash	2026-09-08 19:08:00	3
218	10	120.00	cash	2026-09-08 15:09:00	3
219	14	2160.00	bank_transfer	2026-09-07 17:59:00	3
220	15	525.00	online	2026-09-09 15:41:00	3
221	22	60.00	bank_transfer	2026-09-08 15:44:00	2
222	1	180.00	cash	2026-09-09 10:52:00	3
223	7	1033.13	cash	2026-09-10 17:07:00	3
224	11	1860.00	cash	2026-09-08 19:47:00	3
225	18	2400.00	online	2026-09-09 12:37:00	2
226	19	360.00	online	2026-09-09 12:03:00	3
227	1	360.00	online	2026-09-11 13:11:00	3
228	2	1020.00	online	2026-09-10 19:22:00	3
229	4	960.00	online	2026-09-09 18:36:00	2
230	5	480.00	cash	2026-09-09 13:18:00	2
231	9	1140.00	online	2026-09-11 17:23:00	2
232	12	1140.00	cash	2026-09-09 18:14:00	3
233	13	510.00	cash	2026-09-09 18:08:00	3
234	17	1350.00	cash	2026-09-10 17:38:00	3
235	21	1031.25	bank_transfer	2026-09-10 13:54:00	2
236	4	240.00	bank_transfer	2026-09-11 12:31:00	3
237	5	60.00	cash	2026-09-10 19:43:00	3
238	19	720.00	online	2026-09-11 19:01:00	3
239	14	840.00	online	2026-09-12 16:26:00	3
240	22	180.00	cash	2026-09-11 11:09:00	2
241	6	750.00	online	2026-09-14 10:44:00	2
242	14	240.00	cash	2026-09-13 14:19:00	2
243	19	840.00	cash	2026-09-14 16:50:00	2
244	1	240.00	online	2026-09-14 13:26:00	2
245	4	420.00	cash	2026-09-15 17:58:00	2
246	8	1440.00	cash	2026-09-15 16:43:00	2
247	13	1890.00	cash	2026-09-13 17:58:00	3
248	19	300.00	online	2026-09-14 16:42:00	3
249	21	150.00	cash	2026-09-13 14:10:00	3
250	9	390.00	online	2026-09-15 15:46:00	2
251	10	1200.00	online	2026-09-15 10:47:00	2
252	13	420.00	cash	2026-09-15 11:01:00	2
253	14	120.00	cash	2026-09-16 12:07:00	3
254	21	270.00	online	2026-09-16 13:31:00	3
255	5	840.00	cash	2026-09-15 13:54:00	2
256	6	1650.00	online	2026-09-16 18:12:00	2
257	10	180.00	cash	2026-09-17 17:31:00	3
258	11	4260.00	cash	2026-09-16 19:53:00	3
259	12	1140.00	online	2026-09-17 16:26:00	3
260	7	1440.00	online	2026-09-16 11:55:00	2
261	9	750.00	cash	2026-09-18 17:46:00	2
262	10	180.00	online	2026-09-16 13:28:00	3
263	12	120.00	cash	2026-09-17 18:10:00	2
264	17	1110.00	online	2026-09-16 12:51:00	3
265	1	840.00	cash	2026-09-19 19:36:00	2
266	10	180.00	online	2026-09-18 17:06:00	2
267	13	1380.00	bank_transfer	2026-09-18 13:28:00	2
268	10	120.00	cash	2026-09-20 18:36:00	2
269	15	3825.00	online	2026-09-18 14:50:00	2
270	16	1020.00	bank_transfer	2026-09-19 11:51:00	3
271	18	1140.00	cash	2026-09-19 12:26:00	2
272	5	840.00	online	2026-09-20 16:13:00	3
273	14	660.00	cash	2026-09-21 12:41:00	2
274	17	1890.00	cash	2026-09-21 17:48:00	3
275	22	720.00	online	2026-09-21 17:43:00	2
276	4	780.00	cash	2026-09-21 15:00:00	3
277	5	180.00	online	2026-09-20 13:44:00	3
278	8	1620.00	cash	2026-09-22 11:01:00	3
279	10	150.00	bank_transfer	2026-09-21 13:06:00	3
280	11	3060.00	cash	2026-09-21 18:50:00	2
281	18	1140.00	cash	2026-09-21 11:50:00	2
282	19	1260.00	cash	2026-09-22 16:04:00	2
283	1	240.00	online	2026-09-21 17:14:00	2
284	6	1500.00	online	2026-09-22 16:13:00	3
285	7	420.00	cash	2026-09-21 15:01:00	2
286	9	720.00	online	2026-09-22 10:01:00	2
287	10	270.00	bank_transfer	2026-09-23 12:21:00	2
288	11	600.00	online	2026-09-21 10:53:00	2
289	14	420.00	cash	2026-09-21 15:51:00	3
290	22	300.00	bank_transfer	2026-09-21 13:34:00	3
291	8	240.00	cash	2026-09-22 15:12:00	3
292	14	660.00	cash	2026-09-24 18:58:00	3
293	15	600.00	online	2026-09-23 16:52:00	2
294	19	1920.00	cash	2026-09-24 13:30:00	2
295	24	165.00	online	2026-07-25 15:44:00	3
296	29	550.00	cash	2026-07-25 12:44:00	2
297	32	110.00	cash	2026-07-26 18:18:00	2
298	35	330.00	bank_transfer	2026-07-26 11:23:00	2
299	40	330.00	cash	2026-07-24 11:40:00	3
300	30	550.00	online	2026-07-27 12:21:00	2
301	41	330.00	bank_transfer	2026-07-26 10:39:00	2
302	28	440.00	cash	2026-07-30 15:31:00	3
303	37	412.50	cash	2026-07-30 12:12:00	3
304	25	495.00	cash	2026-07-30 16:07:00	3
305	26	880.00	cash	2026-07-31 11:00:00	2
306	31	1705.00	online	2026-07-31 19:33:00	3
307	31	495.00	bank_transfer	2026-08-01 15:24:00	3
308	36	1210.00	cash	2026-08-01 11:21:00	2
309	38	2200.00	bank_transfer	2026-08-02 19:47:00	2
310	41	330.00	cash	2026-08-02 12:33:00	2
311	42	1705.00	bank_transfer	2026-08-02 12:52:00	3
312	27	2475.00	cash	2026-08-05 19:11:00	3
313	31	440.00	online	2026-08-04 14:40:00	3
314	33	715.00	cash	2026-08-05 18:14:00	2
315	39	880.00	cash	2026-08-05 16:19:00	2
316	40	1045.00	bank_transfer	2026-08-05 12:25:00	2
317	27	220.00	cash	2026-08-06 16:01:00	2
318	28	1430.00	cash	2026-08-07 16:04:00	3
319	35	2145.00	cash	2026-08-05 16:06:00	2
320	36	110.00	cash	2026-08-06 11:33:00	3
321	42	330.00	cash	2026-08-06 18:35:00	3
322	23	742.50	cash	2026-08-09 13:53:00	2
323	27	715.00	cash	2026-08-08 18:52:00	2
324	31	440.00	cash	2026-08-08 15:06:00	2
325	35	385.00	cash	2026-08-09 18:57:00	2
326	38	660.00	cash	2026-08-08 16:23:00	3
327	25	330.00	cash	2026-08-10 10:19:00	2
328	31	440.00	cash	2026-08-11 15:13:00	3
329	34	1540.00	bank_transfer	2026-08-10 15:19:00	2
330	35	385.00	online	2026-08-09 15:23:00	3
331	39	330.00	online	2026-08-09 11:08:00	2
332	40	412.50	bank_transfer	2026-08-09 13:45:00	3
333	42	990.00	cash	2026-08-11 17:48:00	2
334	26	1320.00	online	2026-08-12 12:16:00	2
335	31	247.50	cash	2026-08-13 14:55:00	2
336	33	605.00	online	2026-08-12 12:28:00	2
337	36	825.00	cash	2026-08-12 12:52:00	2
338	37	1787.50	online	2026-08-13 14:01:00	3
339	38	1595.00	cash	2026-08-13 13:04:00	2
340	39	165.00	bank_transfer	2026-08-12 11:46:00	2
341	25	330.00	cash	2026-08-14 11:07:00	3
342	29	1650.00	cash	2026-08-14 15:20:00	3
343	37	275.00	cash	2026-08-15 17:34:00	2
344	28	577.50	online	2026-08-15 13:25:00	2
345	29	1650.00	online	2026-08-17 19:53:00	2
346	35	522.50	online	2026-08-15 14:06:00	2
347	36	440.00	online	2026-08-15 13:18:00	2
348	38	935.00	online	2026-08-16 13:35:00	2
349	40	962.50	bank_transfer	2026-08-17 10:36:00	3
350	41	1100.00	bank_transfer	2026-08-15 15:48:00	3
351	23	1732.50	online	2026-08-18 15:05:00	3
352	31	811.25	cash	2026-08-17 14:24:00	2
353	34	357.50	online	2026-08-18 17:29:00	3
354	35	852.50	cash	2026-08-18 16:12:00	3
355	28	426.25	cash	2026-08-21 18:49:00	2
356	30	2915.00	cash	2026-08-21 19:00:00	3
357	32	962.50	online	2026-08-19 17:41:00	3
358	26	385.00	bank_transfer	2026-08-21 16:57:00	3
359	29	825.00	online	2026-08-23 19:50:00	3
360	35	715.00	cash	2026-08-23 19:09:00	2
361	40	275.00	bank_transfer	2026-08-23 15:11:00	2
362	42	1265.00	online	2026-08-23 16:49:00	3
363	24	1320.00	online	2026-08-24 11:37:00	3
364	25	385.00	online	2026-08-24 17:27:00	3
365	33	770.00	cash	2026-08-25 14:37:00	3
366	40	275.00	cash	2026-08-23 15:15:00	2
367	41	550.00	cash	2026-08-24 11:00:00	3
368	23	825.00	online	2026-08-26 18:00:00	2
369	26	82.50	cash	2026-08-26 19:50:00	3
370	28	1251.25	cash	2026-08-25 15:55:00	2
371	35	275.00	online	2026-08-27 17:17:00	3
372	38	852.50	online	2026-08-26 18:53:00	2
373	41	165.00	bank_transfer	2026-08-25 13:00:00	2
374	26	151.25	cash	2026-08-28 19:18:00	2
375	27	3190.00	online	2026-08-28 14:54:00	2
376	29	1870.00	cash	2026-08-28 17:09:00	2
377	32	563.75	bank_transfer	2026-08-27 10:38:00	3
378	36	1155.00	online	2026-08-29 14:53:00	2
379	38	1292.50	cash	2026-08-28 15:28:00	3
380	25	330.00	cash	2026-08-31 13:27:00	2
381	27	192.50	cash	2026-08-31 16:27:00	3
382	30	1210.00	cash	2026-08-30 12:36:00	3
383	35	275.00	online	2026-08-30 14:05:00	3
384	42	1210.00	cash	2026-08-31 15:29:00	3
385	27	343.75	online	2026-08-31 18:47:00	2
386	36	220.00	cash	2026-08-31 14:29:00	2
387	38	935.00	online	2026-09-02 19:28:00	2
388	41	247.50	cash	2026-08-31 12:22:00	2
389	28	715.00	online	2026-09-04 15:22:00	2
390	34	1347.50	cash	2026-09-03 13:03:00	3
391	35	330.00	cash	2026-09-03 16:45:00	3
392	36	110.00	bank_transfer	2026-09-02 18:36:00	2
393	41	412.50	cash	2026-09-03 14:41:00	2
394	42	660.00	cash	2026-09-02 12:13:00	3
395	23	522.50	online	2026-09-04 17:45:00	3
396	32	556.88	online	2026-09-06 17:17:00	2
397	33	770.00	bank_transfer	2026-09-04 14:47:00	2
398	35	330.00	online	2026-09-04 13:44:00	3
399	38	825.00	cash	2026-09-05 19:24:00	3
400	40	1650.00	online	2026-09-05 10:55:00	3
401	26	811.25	online	2026-09-07 14:55:00	3
402	27	1718.75	cash	2026-09-08 10:14:00	2
403	29	2145.00	cash	2026-09-07 10:35:00	2
404	30	412.50	cash	2026-09-07 10:43:00	3
405	32	556.87	cash	2026-09-08 17:07:00	2
406	33	220.00	cash	2026-09-08 16:04:00	3
407	35	660.00	online	2026-09-07 16:57:00	3
408	39	2035.00	bank_transfer	2026-09-08 10:06:00	2
409	23	343.75	online	2026-09-08 12:04:00	2
410	28	770.00	cash	2026-09-09 11:21:00	3
411	32	55.00	cash	2026-09-09 16:40:00	3
412	23	171.88	online	2026-09-11 16:31:00	3
413	24	3355.00	cash	2026-09-12 11:22:00	2
414	26	275.00	cash	2026-09-11 14:29:00	2
415	38	1320.00	cash	2026-09-10 19:24:00	2
416	41	330.00	online	2026-09-11 12:12:00	2
417	28	660.00	cash	2026-09-14 13:00:00	2
418	34	770.00	cash	2026-09-14 13:02:00	3
419	42	1375.00	online	2026-09-14 16:01:00	2
420	25	385.00	cash	2026-09-15 11:02:00	3
421	30	618.75	cash	2026-09-14 14:07:00	3
422	39	605.00	online	2026-09-16 15:33:00	3
423	41	660.00	online	2026-09-14 12:33:00	3
424	42	330.00	cash	2026-09-14 10:19:00	2
425	30	893.75	cash	2026-09-18 15:46:00	3
426	31	6586.25	bank_transfer	2026-09-16 16:23:00	2
427	34	220.00	cash	2026-09-18 14:21:00	2
428	38	1375.00	online	2026-09-18 17:25:00	2
429	26	935.00	cash	2026-09-20 13:19:00	2
430	38	220.00	cash	2026-09-19 14:05:00	3
431	24	1045.00	bank_transfer	2026-09-20 14:50:00	2
432	27	2475.00	cash	2026-09-20 14:19:00	2
433	28	275.00	cash	2026-09-22 13:09:00	3
434	29	3905.00	cash	2026-09-22 16:44:00	2
435	35	1265.00	online	2026-09-20 16:49:00	3
436	41	330.00	online	2026-09-22 10:14:00	2
437	23	1491.87	online	2026-09-24 16:15:00	2
438	24	220.00	online	2026-09-24 17:27:00	3
439	33	1210.00	cash	2026-09-24 11:24:00	2
440	38	302.50	online	2026-09-24 11:53:00	3
441	43	350.00	online	2026-07-26 16:35:00	3
442	46	140.00	cash	2026-07-25 11:42:00	3
443	49	210.00	online	2026-07-25 17:10:00	2
444	51	35.00	online	2026-07-26 12:43:00	2
445	58	210.00	bank_transfer	2026-07-26 19:46:00	3
446	47	350.00	cash	2026-07-29 11:21:00	2
447	59	560.00	online	2026-07-28 13:56:00	3
448	45	1120.00	cash	2026-08-01 19:17:00	3
449	46	630.00	online	2026-08-01 12:33:00	3
450	47	210.00	online	2026-08-03 17:29:00	2
451	52	1330.00	cash	2026-08-01 11:34:00	2
452	55	1050.00	bank_transfer	2026-08-03 17:49:00	2
453	52	385.00	cash	2026-08-07 14:18:00	3
454	53	700.00	cash	2026-08-07 18:47:00	2
455	58	420.00	online	2026-08-07 19:30:00	2
456	47	175.00	online	2026-08-09 11:49:00	3
457	52	1085.00	cash	2026-08-11 15:29:00	3
458	59	910.00	cash	2026-08-09 19:43:00	3
459	43	1750.00	cash	2026-08-15 11:29:00	2
460	44	1155.00	cash	2026-08-13 15:23:00	3
461	50	1750.00	cash	2026-08-14 10:17:00	3
462	51	227.50	cash	2026-08-13 12:33:00	2
463	53	350.00	cash	2026-08-15 13:55:00	3
464	56	1400.00	bank_transfer	2026-08-13 12:23:00	2
465	58	280.00	cash	2026-08-14 14:39:00	3
466	59	280.00	cash	2026-08-14 10:47:00	2
467	54	1120.00	bank_transfer	2026-08-19 17:42:00	2
468	58	210.00	online	2026-08-19 12:06:00	2
469	45	1400.00	cash	2026-08-22 12:57:00	3
470	46	700.00	bank_transfer	2026-08-21 13:28:00	2
471	49	630.00	cash	2026-08-21 19:30:00	2
472	52	770.00	cash	2026-08-21 15:56:00	3
473	55	665.00	cash	2026-08-23 17:27:00	2
474	60	2380.00	bank_transfer	2026-08-23 19:55:00	3
475	49	210.00	bank_transfer	2026-08-27 15:47:00	3
476	52	1470.00	cash	2026-08-26 19:34:00	2
477	56	560.00	online	2026-08-27 12:48:00	3
478	57	1190.00	cash	2026-08-26 17:57:00	3
479	44	1732.50	bank_transfer	2026-08-29 18:37:00	2
480	45	175.00	bank_transfer	2026-08-31 17:34:00	3
481	46	490.00	cash	2026-08-30 18:52:00	2
482	49	210.00	cash	2026-08-30 11:10:00	2
483	52	700.00	bank_transfer	2026-08-29 11:43:00	3
484	53	385.00	online	2026-08-31 10:45:00	3
485	56	140.00	online	2026-08-30 18:44:00	3
486	45	525.00	online	2026-09-02 19:02:00	2
487	50	1470.00	bank_transfer	2026-09-03 13:38:00	2
488	58	1050.00	cash	2026-09-03 12:15:00	3
489	59	1190.00	cash	2026-09-03 19:06:00	2
490	45	350.00	cash	2026-09-08 14:56:00	3
491	55	822.50	cash	2026-09-06 17:16:00	2
492	43	945.00	cash	2026-09-12 11:26:00	2
493	45	140.00	cash	2026-09-10 11:43:00	2
494	46	980.00	cash	2026-09-11 19:07:00	2
495	48	3010.00	cash	2026-09-11 19:41:00	3
496	59	490.00	cash	2026-09-10 14:40:00	2
497	50	420.00	online	2026-09-14 12:26:00	3
498	53	402.50	cash	2026-09-16 18:47:00	2
499	56	560.00	bank_transfer	2026-09-14 15:54:00	2
500	59	280.00	cash	2026-09-14 15:39:00	3
501	52	2800.00	cash	2026-09-20 13:44:00	3
502	43	1645.00	cash	2026-09-24 13:30:00	2
503	54	385.00	cash	2026-09-24 19:12:00	2
504	56	210.00	cash	2026-09-22 12:25:00	3
505	9	15000.00	cash	2026-12-15 10:03:19.348971	2
506	9	500.00	cash	2026-12-15 10:04:28.369729	2
507	19	5000.00	online	2026-12-19 14:25:17.779726	6
\.


--
-- Data for Name: production_batch; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.production_batch (batch_id, batch_date, bottles_filled, caps_used, entered_by) FROM stdin;
1	2026-07-25	782	789	1
2	2026-07-26	539	552	1
3	2026-07-27	599	609	1
4	2026-08-03	864	876	1
5	2026-08-06	619	623	1
6	2026-08-08	533	545	1
7	2026-08-09	632	642	1
8	2026-08-10	850	862	1
9	2026-08-11	887	900	1
10	2026-08-12	441	456	1
11	2026-08-13	676	677	1
12	2026-08-15	732	734	1
13	2026-08-20	410	414	1
14	2026-08-21	642	645	1
15	2026-08-23	758	766	1
16	2026-08-25	710	713	1
17	2026-08-27	559	562	1
18	2026-09-01	882	888	1
19	2026-09-02	753	760	1
20	2026-09-03	795	804	1
21	2026-09-06	689	690	1
22	2026-09-07	619	630	1
23	2026-09-08	731	741	1
24	2026-09-09	615	630	1
25	2026-09-10	891	902	1
26	2026-09-14	775	783	1
27	2026-09-18	822	830	1
28	2026-09-19	525	527	1
29	2026-09-20	630	637	1
30	2026-12-13	20	20	1
31	2026-12-13	40	40	1
32	2026-12-13	10	10	1
33	2026-12-19	10	10	1
34	2026-12-22	50	50	6
\.


--
-- Data for Name: region; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.region (region_id, name) FROM stdin;
1	GEHS
2	Satellite Town
3	Star Villas
\.


--
-- Data for Name: region_price; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.region_price (price_id, region_id, price_per_bottle, effective_from) FROM stdin;
1	1	60.00	2025-01-01
2	2	55.00	2025-01-01
3	3	70.00	2025-01-01
\.


--
-- Data for Name: region_schedule; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.region_schedule (schedule_id, region_id, interval_days, effective_from) FROM stdin;
1	1	1	2025-01-01
2	2	2	2025-01-01
3	3	4	2025-01-01
\.


--
-- Data for Name: role; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.role (role_id, role_name) FROM stdin;
1	data_entry
2	analyst
3	driver
4	plant_supervisor
5	data_admin
\.


--
-- Data for Name: supply_run; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.supply_run (run_id, run_date, driver_id) FROM stdin;
1	2026-07-24	4
2	2026-07-25	4
3	2026-07-26	4
4	2026-07-27	4
5	2026-07-28	4
6	2026-07-29	4
7	2026-07-30	4
8	2026-07-31	4
9	2026-08-01	4
10	2026-08-02	4
11	2026-08-03	4
12	2026-08-04	4
13	2026-08-05	4
14	2026-08-06	4
15	2026-08-07	4
16	2026-08-08	4
17	2026-08-09	4
18	2026-08-10	4
19	2026-08-11	4
20	2026-08-12	4
21	2026-08-13	4
22	2026-08-14	4
23	2026-08-15	4
24	2026-08-16	4
25	2026-08-17	4
26	2026-08-18	4
27	2026-08-19	4
28	2026-08-20	4
29	2026-08-21	4
30	2026-08-22	4
31	2026-08-23	4
32	2026-08-24	4
33	2026-08-25	4
34	2026-08-26	4
35	2026-08-27	4
36	2026-08-28	4
37	2026-08-29	4
38	2026-08-30	4
39	2026-08-31	4
40	2026-09-01	4
41	2026-09-02	4
42	2026-09-03	4
43	2026-09-04	4
44	2026-09-05	4
45	2026-09-06	4
46	2026-09-07	4
47	2026-09-08	4
48	2026-09-09	4
49	2026-09-10	4
50	2026-09-11	4
51	2026-09-12	4
52	2026-09-13	4
53	2026-09-14	4
54	2026-09-15	4
55	2026-09-16	4
56	2026-09-17	4
57	2026-09-18	4
58	2026-09-19	4
59	2026-09-20	4
60	2026-09-21	4
61	2026-09-22	4
62	2026-07-24	4
63	2026-07-26	4
64	2026-07-28	4
65	2026-07-30	4
66	2026-08-01	4
67	2026-08-03	4
68	2026-08-05	4
69	2026-08-07	4
70	2026-08-09	4
71	2026-08-11	4
72	2026-08-13	4
73	2026-08-15	4
74	2026-08-17	4
75	2026-08-19	4
76	2026-08-21	4
77	2026-08-23	4
78	2026-08-25	4
79	2026-08-27	4
80	2026-08-29	4
81	2026-08-31	4
82	2026-09-02	4
83	2026-09-04	4
84	2026-09-06	4
85	2026-09-08	4
86	2026-09-10	4
87	2026-09-12	4
88	2026-09-14	4
89	2026-09-16	4
90	2026-09-18	4
91	2026-09-20	4
92	2026-09-22	4
93	2026-07-24	4
94	2026-07-28	4
95	2026-08-01	4
96	2026-08-05	4
97	2026-08-09	4
98	2026-08-13	4
99	2026-08-17	4
100	2026-08-21	4
101	2026-08-25	4
102	2026-08-29	4
103	2026-09-02	4
104	2026-09-06	4
105	2026-09-10	4
106	2026-09-14	4
107	2026-09-18	4
108	2026-09-22	4
109	2026-12-13	4
110	2026-12-13	4
\.


--
-- Data for Name: supply_run_region; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.supply_run_region (run_id, region_id) FROM stdin;
1	1
2	1
3	1
4	1
5	1
6	1
7	1
8	1
9	1
10	1
11	1
12	1
13	1
14	1
15	1
16	1
17	1
18	1
19	1
20	1
21	1
22	1
23	1
24	1
25	1
26	1
27	1
28	1
29	1
30	1
31	1
32	1
33	1
34	1
35	1
36	1
37	1
38	1
39	1
40	1
41	1
42	1
43	1
44	1
45	1
46	1
47	1
48	1
49	1
50	1
51	1
52	1
53	1
54	1
55	1
56	1
57	1
58	1
59	1
60	1
61	1
62	2
63	2
64	2
65	2
66	2
67	2
68	2
69	2
70	2
71	2
72	2
73	2
74	2
75	2
76	2
77	2
78	2
79	2
80	2
81	2
82	2
83	2
84	2
85	2
86	2
87	2
88	2
89	2
90	2
91	2
92	2
93	3
94	3
95	3
96	3
97	3
98	3
99	3
100	3
101	3
102	3
103	3
104	3
105	3
106	3
107	3
108	3
109	3
110	2
\.


--
-- Data for Name: vendor; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.vendor (vendor_id, name, phone) FROM stdin;
1	Al-Amin Plastics	0300-1234567
2	Crown Packaging Co.	0321-9876543
3	Prime Caps Enterprises	0333-4455667
\.


--
-- Name: app_user_user_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.app_user_user_id_seq', 1, true);


--
-- Name: audit_log_audit_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.audit_log_audit_id_seq', 3, true);


--
-- Name: cap_purchase_purchase_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.cap_purchase_purchase_id_seq', 6, true);


--
-- Name: customer_customer_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.customer_customer_id_seq', 62, true);


--
-- Name: delivery_delivery_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.delivery_delivery_id_seq', 1805, true);


--
-- Name: employee_employee_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.employee_employee_id_seq', 6, true);


--
-- Name: payment_payment_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.payment_payment_id_seq', 507, true);


--
-- Name: production_batch_batch_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.production_batch_batch_id_seq', 34, true);


--
-- Name: region_price_price_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.region_price_price_id_seq', 3, true);


--
-- Name: region_region_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.region_region_id_seq', 3, true);


--
-- Name: region_schedule_schedule_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.region_schedule_schedule_id_seq', 3, true);


--
-- Name: supply_run_run_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.supply_run_run_id_seq', 110, true);


--
-- Name: vendor_vendor_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.vendor_vendor_id_seq', 3, true);


--
-- Name: app_user app_user_employee_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_user
    ADD CONSTRAINT app_user_employee_id_key UNIQUE (employee_id);


--
-- Name: app_user app_user_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_user
    ADD CONSTRAINT app_user_pkey PRIMARY KEY (user_id);


--
-- Name: app_user app_user_username_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_user
    ADD CONSTRAINT app_user_username_key UNIQUE (username);


--
-- Name: audit_log audit_log_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_log
    ADD CONSTRAINT audit_log_pkey PRIMARY KEY (audit_id);


--
-- Name: cap_purchase cap_purchase_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cap_purchase
    ADD CONSTRAINT cap_purchase_pkey PRIMARY KEY (purchase_id);


--
-- Name: customer customer_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.customer
    ADD CONSTRAINT customer_pkey PRIMARY KEY (customer_id);


--
-- Name: delivery delivery_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery
    ADD CONSTRAINT delivery_pkey PRIMARY KEY (delivery_id);


--
-- Name: employee employee_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee
    ADD CONSTRAINT employee_pkey PRIMARY KEY (employee_id);


--
-- Name: employee_role employee_role_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_role
    ADD CONSTRAINT employee_role_pkey PRIMARY KEY (employee_id, role_id);


--
-- Name: employee employee_username_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee
    ADD CONSTRAINT employee_username_key UNIQUE (username);


--
-- Name: payment payment_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment
    ADD CONSTRAINT payment_pkey PRIMARY KEY (payment_id);


--
-- Name: production_batch production_batch_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.production_batch
    ADD CONSTRAINT production_batch_pkey PRIMARY KEY (batch_id);


--
-- Name: region region_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.region
    ADD CONSTRAINT region_name_key UNIQUE (name);


--
-- Name: region region_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.region
    ADD CONSTRAINT region_pkey PRIMARY KEY (region_id);


--
-- Name: region_price region_price_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.region_price
    ADD CONSTRAINT region_price_pkey PRIMARY KEY (price_id);


--
-- Name: region_price region_price_region_id_effective_from_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.region_price
    ADD CONSTRAINT region_price_region_id_effective_from_key UNIQUE (region_id, effective_from);


--
-- Name: region_schedule region_schedule_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.region_schedule
    ADD CONSTRAINT region_schedule_pkey PRIMARY KEY (schedule_id);


--
-- Name: region_schedule region_schedule_region_id_effective_from_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.region_schedule
    ADD CONSTRAINT region_schedule_region_id_effective_from_key UNIQUE (region_id, effective_from);


--
-- Name: role role_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role
    ADD CONSTRAINT role_pkey PRIMARY KEY (role_id);


--
-- Name: supply_run supply_run_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.supply_run
    ADD CONSTRAINT supply_run_pkey PRIMARY KEY (run_id);


--
-- Name: supply_run_region supply_run_region_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.supply_run_region
    ADD CONSTRAINT supply_run_region_pkey PRIMARY KEY (run_id, region_id);


--
-- Name: delivery uq_delivery_run_customer; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery
    ADD CONSTRAINT uq_delivery_run_customer UNIQUE (run_id, customer_id);


--
-- Name: role uq_role_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role
    ADD CONSTRAINT uq_role_name UNIQUE (role_name);


--
-- Name: vendor vendor_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vendor
    ADD CONSTRAINT vendor_pkey PRIMARY KEY (vendor_id);


--
-- Name: idx_audit_record; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_audit_record ON public.audit_log USING btree (table_name, record_id);


--
-- Name: idx_audit_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_audit_time ON public.audit_log USING btree (changed_at DESC, audit_id DESC);


--
-- Name: delivery trg_audit_delivery; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_audit_delivery AFTER INSERT OR DELETE OR UPDATE ON public.delivery FOR EACH ROW EXECUTE FUNCTION public.fn_audit('delivery_id');


--
-- Name: payment trg_audit_payment; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_audit_payment AFTER INSERT OR DELETE OR UPDATE ON public.payment FOR EACH ROW EXECUTE FUNCTION public.fn_audit('payment_id');


--
-- Name: app_user app_user_employee_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_user
    ADD CONSTRAINT app_user_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES public.employee(employee_id) ON DELETE CASCADE;


--
-- Name: audit_log audit_log_changed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_log
    ADD CONSTRAINT audit_log_changed_by_fkey FOREIGN KEY (changed_by) REFERENCES public.employee(employee_id) ON DELETE SET NULL;


--
-- Name: cap_purchase cap_purchase_vendor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cap_purchase
    ADD CONSTRAINT cap_purchase_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendor(vendor_id);


--
-- Name: customer customer_region_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.customer
    ADD CONSTRAINT customer_region_id_fkey FOREIGN KEY (region_id) REFERENCES public.region(region_id);


--
-- Name: delivery delivery_customer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery
    ADD CONSTRAINT delivery_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customer(customer_id);


--
-- Name: delivery delivery_entered_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery
    ADD CONSTRAINT delivery_entered_by_fkey FOREIGN KEY (entered_by) REFERENCES public.employee(employee_id);


--
-- Name: delivery delivery_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery
    ADD CONSTRAINT delivery_run_id_fkey FOREIGN KEY (run_id) REFERENCES public.supply_run(run_id);


--
-- Name: employee_role fk_employee_role_employee; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_role
    ADD CONSTRAINT fk_employee_role_employee FOREIGN KEY (employee_id) REFERENCES public.employee(employee_id) ON DELETE CASCADE;


--
-- Name: employee_role fk_employee_role_role; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_role
    ADD CONSTRAINT fk_employee_role_role FOREIGN KEY (role_id) REFERENCES public.role(role_id);


--
-- Name: payment payment_customer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment
    ADD CONSTRAINT payment_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customer(customer_id);


--
-- Name: payment payment_entered_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment
    ADD CONSTRAINT payment_entered_by_fkey FOREIGN KEY (entered_by) REFERENCES public.employee(employee_id);


--
-- Name: production_batch production_batch_entered_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.production_batch
    ADD CONSTRAINT production_batch_entered_by_fkey FOREIGN KEY (entered_by) REFERENCES public.employee(employee_id);


--
-- Name: region_price region_price_region_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.region_price
    ADD CONSTRAINT region_price_region_id_fkey FOREIGN KEY (region_id) REFERENCES public.region(region_id);


--
-- Name: region_schedule region_schedule_region_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.region_schedule
    ADD CONSTRAINT region_schedule_region_id_fkey FOREIGN KEY (region_id) REFERENCES public.region(region_id);


--
-- Name: supply_run supply_run_driver_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.supply_run
    ADD CONSTRAINT supply_run_driver_id_fkey FOREIGN KEY (driver_id) REFERENCES public.employee(employee_id);


--
-- Name: supply_run_region supply_run_region_region_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.supply_run_region
    ADD CONSTRAINT supply_run_region_region_id_fkey FOREIGN KEY (region_id) REFERENCES public.region(region_id);


--
-- Name: supply_run_region supply_run_region_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.supply_run_region
    ADD CONSTRAINT supply_run_region_run_id_fkey FOREIGN KEY (run_id) REFERENCES public.supply_run(run_id);


--
-- Name: TABLE app_user; Type: ACL; Schema: public; Owner: -
--



--
-- Name: SEQUENCE app_user_user_id_seq; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE audit_log; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE cap_purchase; Type: ACL; Schema: public; Owner: -
--



--
-- Name: SEQUENCE cap_purchase_purchase_id_seq; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE customer; Type: ACL; Schema: public; Owner: -
--



--
-- Name: SEQUENCE customer_customer_id_seq; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE delivery; Type: ACL; Schema: public; Owner: -
--



--
-- Name: SEQUENCE delivery_delivery_id_seq; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE employee; Type: ACL; Schema: public; Owner: -
--



--
-- Name: SEQUENCE employee_employee_id_seq; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE employee_role; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE payment; Type: ACL; Schema: public; Owner: -
--



--
-- Name: SEQUENCE payment_payment_id_seq; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE production_batch; Type: ACL; Schema: public; Owner: -
--



--
-- Name: SEQUENCE production_batch_batch_id_seq; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE region; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE region_price; Type: ACL; Schema: public; Owner: -
--



--
-- Name: SEQUENCE region_price_price_id_seq; Type: ACL; Schema: public; Owner: -
--



--
-- Name: SEQUENCE region_region_id_seq; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE region_schedule; Type: ACL; Schema: public; Owner: -
--



--
-- Name: SEQUENCE region_schedule_schedule_id_seq; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE role; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE supply_run; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE supply_run_region; Type: ACL; Schema: public; Owner: -
--



--
-- Name: SEQUENCE supply_run_run_id_seq; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE v_cap_stock; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE v_customer_balance; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE v_customer_balance_aging; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE v_customer_bottles_held; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE v_filled_vs_delivered; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE v_payments_monthly_by_method; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE v_production_monthly; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE v_sales_daily_by_region; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE v_sales_monthly_by_region; Type: ACL; Schema: public; Owner: -
--



--
-- Name: TABLE vendor; Type: ACL; Schema: public; Owner: -
--



--
-- Name: SEQUENCE vendor_vendor_id_seq; Type: ACL; Schema: public; Owner: -
--



--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: public; Owner: -
--



--
-- PostgreSQL database dump complete
--


