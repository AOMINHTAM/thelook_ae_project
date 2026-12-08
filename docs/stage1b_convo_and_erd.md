# Stage 1 — Sprint 1B: CoNVO, Data Profiling, Star Schema ERD & Bus Matrix (1A + 1B)

> **Phạm vi Sprint 1B:** Mở rộng trên 2 bảng nguồn `raw.events` và `raw.inventory_items` để hoàn thiện **Periodic Snapshot Fact (`fct_inventory_monthly`)**, **Factless Fact (`fct_web_events`)**, **Junk Dimension (`dim_event_context`)**, và **2 Singular Reconciliation Tests**.

---

## 1. CoNVO Scoping & Logic Tree

### C — Context (Bối cảnh & Hiện trạng)
* Sprint 1A đã hoàn thiện góc nhìn **Đơn hàng & Giao vận** (`fct_order_items`, `fct_order_fulfillment`), nhưng doanh nghiệp vẫn thiếu 2 mảnh ghép quan trọng: **tồn kho vật lý theo thời gian** và **hành vi duyệt web trước khi mua/hủy**.
* Dữ liệu tồn kho (`raw.inventory_items`) trải dài từ `2018-11-08` đến `2024-01-22` ở grain từng đơn vị vật lý (`inventory_item_id`), còn dữ liệu sự kiện web (`raw.events`) có `2,431,963` dòng bao gồm cả khách vãng lai (`user_id IS NULL`).

### N — Needs (Câu hỏi nghiệp vụ cốt lõi)
1. **Supply Chain / Inventory Lead:**
   * Tồn kho cuối tháng (`on_hand_qty`, `on_hand_cost_value`) theo `category`, `brand`, `distribution_center` biến động thế nào qua các tháng?
   * Nhóm sản phẩm nào có lượng tồn kho cuối kỳ cao nhưng tốc độ xuất kho (`units_sold_in_month`) thấp (hàng tồn đọng)?
2. **Growth / Product Analytics:**
   * Lưu lượng sự kiện web (`home → department → product → cart → purchase/cancel`) phân bổ thế nào theo `browser` và `traffic_source`?
   * Tỷ lệ chuyển đổi giữa khách đã đăng nhập và khách vãng lai (`guest`), cũng như các sản phẩm được xem nhiều nhất (`event_type = 'product'`) nhưng ít phát sinh đơn hàng?

### V — Vision (Giải pháp mục tiêu)
* **`dim_date` (Mở rộng):** Mở rộng dải ngày lùi về `2018-01-01` → `2026-12-31` để phủ trọn vẹn `2018-11` và `2018-12` của `inventory_items`.
* **`dim_event_context` (Junk Dimension):** Gom 3 thuộc tính phân loại low-cardinality của web event (`event_type`, `browser`, `traffic_source`) vào 1 bảng chiều gọn nhẹ (`<= 150` dòng) + sentinel `'-1'`.
* **`fct_inventory_monthly` (Periodic Snapshot Fact):** Snapshot tồn kho cuối mỗi tháng ở grain `(month_end_date_key, product_sk)` kể từ `first_received_month` của từng SKU.
* **`fct_web_events` (Factless Fact):** Ghi nhận từng sự kiện web ở grain `event_id` với cột đếm chuẩn `1 as event_count`, Zero `NULL` FK.

```mermaid
flowchart TD
    INV["fct_inventory_monthly\n(Periodic Snapshot: month_end_date_key × product_sk)"] --> OH["on_hand_qty (Semi-additive)\nTồn cuối tháng"]
    INV --> OHC["on_hand_cost_value (Semi-additive)\nLũy kế received_cost - sold_cost"]
    INV --> FLW["units_received_in_month / units_sold_in_month\n(Additive theo tháng)"]

    EVT["fct_web_events\n(Factless Fact: event_id)"] --> EC["1 as event_count"]
    EVT --> CTX["dim_event_context (Junk Dim)\nevent_type × browser × traffic_source"]
    EVT --> PRD["dim_products\n(Parse product_id từ uri khi event_type='product')"]
```

### O — Outcomes (Kết quả kỳ vọng)
* Trả lời được bài toán tồn kho theo tháng mà **không phải quét toàn bộ lịch sử** ở tầng BI, đồng thời không làm phình bảng lên ~55 triệu dòng như snapshot ngày × SKU.
* Thống nhất 1 nguồn sự thật cho hành vi web (`2,431,963` events), tách bạch rõ `guest` (`user_sk = '-1'`) và `registered user`.

---

## 2. Data Profiling Summary & Phát hiện Quan trọng

### 2.1. Tổng hợp số liệu đã kiểm chứng trên `warehouse.duckdb`
| Bảng nguồn | Số dòng | PK / Natural Key | Trùng / `NULL` PK | Phát hiện quan trọng |
| :--- | :---: | :--- | :---: | :--- |
| `raw.inventory_items` | `490,705` | `id` | `0` / `0` | `product_id` → `products.id`: `0` orphan, `0` lệch `cost`, `0` lệch `distribution_center_id`. `sold_at IS NULL`: `308,946` (`62.96%`). `sold_at < created_at`: `0` dòng. `product_brand` rỗng/NULL: `401`; `product_name`: `29`. |
| `raw.events` | `2,431,963` | `id` & `(session_id, sequence_number)` | `0` / `0` | `user_id` kiểu `DOUBLE`, có `1,125,671` dòng `NULL` (`46.29%` guest). `user_id` không NULL khớp `100%` `raw.users` (`0` orphan). `browser` (5) × `traffic_source` (5) = `25` tổ hợp; `event_type` = `6` giá trị (`product`: `845,607`, `cart`: `595,994`, `department`: `595,323`, `purchase`: `181,759`, `cancel`: `125,568`, `home`: `87,712`). |

### 2.2. Bẫy dữ liệu trọng yếu: `inventory_items.sold_at` vs `order_items.inventory_item_id`
* Kiểm tra đối chiếu giữa `raw.inventory_items` (`490,705` dòng) và `raw.order_items` (`181,759` dòng) phát hiện:
  * Có `181,759` dòng `inventory_items` có `sold_at IS NOT NULL`, **nhưng `0` dòng trong số đó** khớp với `order_items.inventory_item_id` (`inv_sold_and_in_oi = 0`).
  * Toàn bộ `181,759` dòng `order_items` đều trỏ vào nhóm `inventory_items` có `sold_at IS NULL` (`inv_null_sold_but_in_oi = 181,759`).
* **Quyết định kiến trúc bắt buộc:** `fct_inventory_monthly` **chỉ sử dụng duy nhất 1 nguồn sự thật là `stg_inventory_items`** (`created_at_utc` = nhập kho, `sold_at_utc` = xuất kho). Tuyệt đối không trộn thêm trạng thái bán từ `order_items` vào phép tính tồn kho để tránh tính trùng `363,518` đơn vị đã bán.

---

## 3. Quyết định Kỹ thuật Đã Chốt (4 Điểm Cốt Lõi)

1. **Mở rộng `dim_date` về `2018-01-01`:** Cập nhật `date_spine` trong `dim_date.sql` từ `2018-01-01` → `2026-12-31` để phủ toàn bộ dữ liệu tồn kho `2018-11` và `2018-12`.
2. **Bảo vệ chiều DAG (`intermediate` không `ref()` lên `marts`):** `int_inventory_monthly` **không** gọi `ref('dim_date')`; thay vào đó tự sinh `month_spine` bằng `generate_series` của DuckDB theo dải tháng động (`MIN(created_at_utc)` → `GREATEST(MAX(created_at_utc), MAX(sold_at_utc))`) và quy đổi về ngày cuối tháng (`last_day(...)`).
3. **Chống lệch trung bình tồn kho & tính giá vốn chính xác:**
   * Trong `int_inventory_monthly`, chỉ sinh snapshot cho từng `product_id` kể từ **`first_received_month`** của chính SKU đó trở đi (không sinh dòng `on_hand_qty = 0` cho các tháng trước khi SKU nhập kho lần đầu).
   * Tính `on_hand_cost_value` bằng **cộng dồn trực tiếp `received_cost - sold_cost`** từ `stg_inventory_items` (tránh sai số khi lô nhập có `unit_cost` khác nhau).
4. **Tối ưu & chuẩn hóa `fct_web_events`:**
   * Dùng `try_cast(nullif(regexp_extract(uri, '/product/(\\d+)', 1), '') as bigint)` khi `event_type = 'product'` để tách `product_id` an toàn.
   * Loại bỏ cột `uri` khỏi bảng Mart `fct_web_events` (`2.43M` dòng) để giảm dung lượng lưu trữ, và thêm cột **`1 as event_count`** chuẩn Factless Fact.

---

## 4. Star Schema ERD & Đặc tả Grain (Sprint 1B)

```mermaid
erDiagram
    DIM_DATE ||--o{ FCT_INVENTORY_MONTHLY : "month_end_date_key"
    DIM_PRODUCTS ||--o{ FCT_INVENTORY_MONTHLY : "product_sk"

    DIM_DATE ||--o{ FCT_WEB_EVENTS : "event_date_key"
    DIM_USERS ||--o{ FCT_WEB_EVENTS : "user_sk"
    DIM_PRODUCTS ||--o{ FCT_WEB_EVENTS : "product_sk"
    DIM_EVENT_CONTEXT ||--o{ FCT_WEB_EVENTS : "event_context_sk"

    FCT_INVENTORY_MONTHLY {
        string inventory_monthly_sk PK
        int month_end_date_key FK
        string product_sk FK
        int units_received_in_month
        int units_sold_in_month
        int on_hand_qty "Semi-additive"
        decimal on_hand_cost_value "Semi-additive"
    }

    FCT_WEB_EVENTS {
        int event_id PK
        string session_id "Degenerate Dim"
        int sequence_number "Degenerate Dim"
        int event_date_key FK
        string user_sk FK
        string product_sk FK
        string event_context_sk FK
        int event_count "Always 1"
        timestamp created_at_utc
    }

    DIM_EVENT_CONTEXT {
        string event_context_sk PK
        string event_type
        string browser
        string traffic_source
    }
```

### Đặc tả Grain
| Bảng | Loại bảng (Kimball) | Grain (1 dòng đại diện cho...) | Ghi chú |
| :--- | :--- | :--- | :--- |
| `fct_inventory_monthly` | **Periodic Snapshot Fact** | **1 SKU tại ngày cuối 1 tháng** `(month_end_date_key, product_sk)` | Chỉ tính từ `first_received_month` của từng SKU; `on_hand_qty` và `on_hand_cost_value` là semi-additive. |
| `fct_web_events` | **Factless Fact** | **1 sự kiện tương tác web** (`event_id`) | Guest (`user_id IS NULL`) → `user_sk = '-1'`; non-product events → `product_sk = '-1'`. |
| `dim_event_context` | **Junk Dimension** | **1 tổ hợp `(event_type, browser, traffic_source)`** + `'-1'` | Giảm 3 cột chuỗi lặp trên bảng Fact `2.43M` dòng xuống 1 khóa ngoại `event_context_sk`. |

---

## 5. Enterprise Bus Matrix (Tổng hợp Stage 1: Sprint 1A + Sprint 1B)

| Business Process / Fact Table | Fact Type | Grain | `dim_date` | `dim_users` | `dim_products` | `dim_event_context` |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: |
| **`fct_order_items`** *(1A)* | Transaction | 1 order line-item | ✅ (`order_date`) | ✅ | ✅ | — |
| **`fct_order_fulfillment`** *(1A)* | Accumulating Snapshot | 1 order lifecycle | ✅ (4 roles) | ✅ | — | — |
| **`fct_inventory_monthly`** *(1B)* | Periodic Snapshot | 1 SKU × month-end | ✅ (`month_end_date`) | — | ✅ | — |
| **`fct_web_events`** *(1B)* | Factless Fact | 1 web event | ✅ (`event_date`) | ✅ | ✅ | ✅ |

---

## 6. Kế hoạch Staging & 2 Singular Reconciliation Tests

### 6.1. Quy tắc Defensive Staging (`stg_*`)
* **`stg_events`:** `id` → `event_id`; `cast(user_id as bigint) as user_id`; `timezone('UTC', created_at) as created_at_utc`; `NULLIF(TRIM(...), '')` cho các cột text (`session_id`, `event_type`, `browser`, `traffic_source`, `uri`, `city`, `state`, `postal_code`).
* **`stg_inventory_items`:** `id` → `inventory_item_id`; `timezone('UTC', created_at) as created_at_utc`; `timezone('UTC', sold_at) as sold_at_utc`; `cast(cost as decimal(10, 2)) as unit_cost`.

### 6.2. 2 Singular Reconciliation Tests
1. **`assert_fct_inventory_monthly_reconciliation.sql`:**
   * Tổng `units_received_in_month` toàn bảng `fct_inventory_monthly` = `COUNT(*)` của `stg_inventory_items` (`490,705`).
   * Tổng `units_sold_in_month` toàn bảng `fct_inventory_monthly` = `COUNT(*) FILTER (WHERE sold_at_utc IS NOT NULL)` của `stg_inventory_items` (`181,759`).
   * Tổng `on_hand_qty` tại `MAX(month_end_date_key)` = `490,705 - 181,759 = 308,946`.
2. **`assert_fct_web_events_reconciliation.sql`:**
   * `COUNT(*)` và `SUM(event_count)` trên `fct_web_events` phải bằng `COUNT(*)` trên `stg_events` (`2,431,963`), chứng minh `0` fan-out và `0` silent row drop khi join 3 Dimension (`dim_users`, `dim_products`, `dim_event_context`).
