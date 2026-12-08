# Stage 1 — Sprint 1A: CoNVO Scoping, Data Profiling & Star Schema ERD

> **Phạm vi Sprint 1A:** Core Flow & Zero Fan-Out trên **5 bảng nguồn `raw.*`** (`orders`, `order_items`, `users`, `products`, `distribution_centers`).  
> *(Các bảng `events` và `inventory_items` được tách sang Sprint 1B để xây dựng Factless Fact & Periodic Snapshot Fact).*

---

## 1. CoNVO Scoping & Logic Tree

### C — Context (Bối cảnh & Hiện trạng)
* **Mô hình kinh doanh:** `theLook eCommerce` vận hành đa thị trường (Mỹ, Trung Quốc, Brazil, Hàn Quốc, châu Âu...) với hàng chục nghìn SKU thời trang nam/nữ và 10 trung tâm phân phối.
* **Hiện trạng dữ liệu:** Dữ liệu hiện nằm rời rạc ở các bảng giao dịch (`raw.*`) trong `warehouse.duckdb`, chưa có tầng chuẩn hóa Star Schema và chưa thống nhất định nghĩa chỉ số giữa các phòng ban.
* **Vấn đề kích hoạt:** Doanh số danh nghĩa (GMV) tăng nhưng lợi nhuận thực tế chững lại do tỷ lệ hoàn trả/hủy đơn; đồng thời các đội ngũ đang báo cáo lệch doanh thu do lọc trạng thái đơn hàng khác nhau hoặc nối thẳng `orders` với `order_items` gây nhân đôi dữ liệu (fan-out).

### N — Needs (Câu hỏi nghiệp vụ cốt lõi)
1. **Commercial / Finance Lead:**
   * *Gross Revenue* (`sale_price`, tổng đơn tạo ra), *Booked Net Revenue* (`net_revenue`, loại trừ `Cancelled` và `Returned`, giữ `Complete` + `Shipped` + `Processing`), *Realized Revenue* (`realized_revenue`, chỉ tính đơn `Complete` đã hoàn tất) và *Gross Margin* (`sale_price - product_cost`) đang phân bổ thế nào theo `category`, `brand` và quốc gia khách hàng?
   * Tỷ lệ hoàn trả (`Returned`) và hủy đơn (`Cancelled`) đang tập trung ở nhóm sản phẩm hoặc trung tâm phân phối nào?
2. **Operations / Supply Chain Manager:**
   * Thời gian xử lý qua từng chặng vòng đời đơn hàng (*Tạo đơn → Xuất kho → Giao hàng → Hoàn trả*) mất bao lâu, và điểm nghẽn đang nằm ở khâu nào?
   * Đơn hàng có thời gian giao vận kéo dài có dẫn đến tỷ lệ `Returned` cao hơn không?

### V — Vision (Giải pháp mục tiêu & Logic Tree)
* Xây dựng kiến trúc 3 tầng chuẩn dbt (`staging` → `intermediate` → `marts`) gồm:
  * **1 Transaction Fact (`fct_order_items`):** Phục vụ phân tích doanh thu, biên lợi nhuận, hoàn/hủy theo sản phẩm và khách hàng.
  * **1 Accumulating Snapshot Fact (`fct_order_fulfillment`):** Phục vụ đo lường vòng đời và độ trễ giữa các cột mốc giao vận ở cấp đơn hàng.
  * **1 Role-Playing Date Dimension (`dim_date`)** cùng **Conformed Dimensions (`dim_users`, `dim_products`)** chuẩn hóa, loại bỏ hoàn toàn `NULL` ở khóa ngoại.

#### Logic Tree bóc tách KPI chính

```mermaid
flowchart TD
    RR["Realized Revenue (Complete only)"] --> NR["Booked Net Revenue (Loại Cancelled, Returned)"]
    NR --> GR["Gross Revenue (sale_price — Mọi trạng thái)"]
    GR --> VOL["Số lượng Item bán ra (Order Items)"]
    GR --> ASP["Giá bán mỗi Item (sale_price)"]

    GM["Gross Margin (Lợi nhuận gộp)"] --> GR
    GM --> COGS["Giá vốn hàng bán (product cost)"]

    LT["Order Fulfillment Lead Time"] --> S1["Thời gian xử lý kho: shipped_at - created_at"]
    LT --> S2["Thời gian vận chuyển: delivered_at - shipped_at"]
    LT --> S3["Thời gian hoàn trả (nếu có): returned_at - delivered_at"]
```

### O — Outcomes (Kết quả kỳ vọng)
* **Kinh doanh:** Khoanh vùng được nhóm danh mục/thương hiệu đóng góp biên lợi nhuận cao và các tuyến/kho có tỷ lệ `Returned` hoặc thời gian giao hàng bất thường.
* **Kỹ thuật & Vận hành:** Loại bỏ 100% sai lệch số liệu giữa các phòng ban; đảm bảo **0 fan-out** và **0 silent row drop** khi nối `orders` và `order_items` nhờ đối soát tự động bằng dbt tests.

---

## 2. Data Profiling Summary (Đã kiểm chứng trên `warehouse.duckdb`)

### 2.1. Quy mô bảng, PK & Toàn vẹn tham chiếu
| Bảng nguồn (`raw.*`) | Số dòng | Primary Key | Trùng PK / `NULL` PK | Kết quả kiểm tra FK & `1-N` |
| :--- | :---: | :--- | :---: | :--- |
| `orders` | `125,226` | `order_id` | `0` / `0` | `user_id` → `users.id`: `0` orphan; `num_of_item` khớp 100% với số dòng `order_items` |
| `order_items` | `181,759` | `id` | `0` / `0` | `order_id` → `orders.order_id`: `0` orphan; `product_id` → `products.id`: `0` orphan; `user_id` khớp 100% với `orders.user_id` |
| `users` | `100,000` | `id` | `0` / `0` | Không có đơn hàng mồ côi |
| `products` | `29,120` | `id` | `0` / `0` | `distribution_center_id` → `distribution_centers.id`: `0` orphan |
| `distribution_centers` | `10` | `id` | `0` / `0` | Đủ 10 kho |

### 2.2. Trạng thái, Số đo & Dữ liệu bẩn
* **Trạng thái (`status`):** Gồm 5 giá trị (`Complete`, `Shipped`, `Processing`, `Returned`, `Cancelled`). Toàn bộ item trong cùng 1 `order_id` có `status` đồng nhất (`0` đơn bị lẫn trạng thái) và khớp 100% với `orders.status`.
* **Số đo (`sale_price`, `cost`, `retail_price`):**
  * Giá trị `<= 0` hoặc `NULL`: `0` dòng.
  * `sale_price < cost` hoặc `sale_price > retail_price`: `0` dòng (`sale_price` khớp `retail_price` trên toàn bộ dữ liệu).
* **Cột phân loại (`NULL` / chuỗi rỗng):** `products.brand` có **24 dòng** và `products.name` có **2 dòng** bị `NULL`/rỗng → cần xử lý `NULLIF` + `'Unknown'` ở tầng Staging/Dimension.

### 2.3. Phát hiện quan trọng về Thời gian (Cơ sở chọn Grain & Staging)
1. **Lệch kiểu dữ liệu & Múi giờ ở `raw.orders`:** `created_at` mang kiểu `TIMESTAMP WITH TIME ZONE` (hiển thị theo giờ địa phương `+07:00`), trong khi `shipped_at`, `delivered_at`, `returned_at` là `TIMESTAMP` không múi giờ (UTC gốc). Điều này gây ra **7,955 dòng** có biểu hiện `shipped_at < created_at` với độ lệch tối đa **7.0 giờ** → **bắt buộc chuẩn hóa toàn bộ về UTC** ở `stg_orders`.
2. **Nghịch lý thời gian thật ở `raw.order_items`:** Có **35,872 dòng** có `shipped_at < created_at` (độ lệch tới ~96 giờ dù cùng kiểu `TIMESTAMPTZ`), và **37,514 đơn hàng** có các item mang `created_at` khác nhau.
3. **Mốc thời gian giữa `orders` và `order_items` không giống nhau** (`created_at` khác ở 181,748 dòng, `shipped_at` khác ở 118,281 dòng).
   * → **Quyết định kiến trúc:** Dùng `orders` (sau khi chuẩn hóa UTC) làm nguồn chuẩn cho **Accumulating Snapshot (`fct_order_fulfillment`)** ở grain cấp đơn hàng (`order_id`), và `order_items` làm nguồn chính cho **Transaction Fact (`fct_order_items`)** ở grain cấp dòng sản phẩm.

---

## 3. Star Schema ERD & Đặc tả Grain

### 3.1. Sơ đồ ERD tầng Marts (Gold)

```mermaid
erDiagram
    DIM_USERS ||--o{ FCT_ORDER_ITEMS : "user_sk"
    DIM_PRODUCTS ||--o{ FCT_ORDER_ITEMS : "product_sk"
    DIM_DATE ||--o{ FCT_ORDER_ITEMS : "order_date_key"

    DIM_USERS ||--o{ FCT_ORDER_FULFILLMENT : "user_sk"
    DIM_DATE ||--o{ FCT_ORDER_FULFILLMENT : "order_date_key (Role 1)"
    DIM_DATE ||--o{ FCT_ORDER_FULFILLMENT : "ship_date_key (Role 2)"
    DIM_DATE ||--o{ FCT_ORDER_FULFILLMENT : "delivered_date_key (Role 3)"
    DIM_DATE ||--o{ FCT_ORDER_FULFILLMENT : "returned_date_key (Role 4)"

    FCT_ORDER_ITEMS {
        string order_item_sk PK
        int order_item_id NK
        int order_id "Degenerate Dim"
        string user_sk FK
        string product_sk FK
        int order_date_key FK
        string order_status
        float sale_price
        float product_cost
        float gross_margin
        float net_revenue
        float realized_revenue
        boolean is_completed
        boolean is_returned
        boolean is_cancelled
        timestamp created_at_utc
    }

    FCT_ORDER_FULFILLMENT {
        string order_sk PK
        int order_id NK
        string user_sk FK
        int order_date_key FK
        int ship_date_key FK
        int delivered_date_key FK
        int returned_date_key FK
        string order_status
        int num_of_items
        float total_order_revenue
        float total_order_cost
        float hours_to_ship
        float hours_to_deliver
        float hours_to_return
        boolean has_timestamp_anomaly
    }

    DIM_USERS {
        string user_sk PK
        int user_id NK
        string gender
        int age
        string age_group
        string city
        string state
        string country
        string traffic_source
        date signup_date
    }

    DIM_PRODUCTS {
        string product_sk PK
        int product_id NK
        string sku
        string product_name
        string brand
        string category
        string department
        int distribution_center_id
        string distribution_center_name
        float retail_price
        float standard_cost
    }

    DIM_DATE {
        int date_key PK
        date full_date
        int year
        int quarter
        int month
        string month_name
        int day_of_week
        string day_name
        boolean is_weekend
    }
```

### 3.2. Đặc tả Grain & Quyết định Thiết kế
| Bảng | Loại bảng (Kimball) | Grain (1 dòng đại diện cho...) | Ghi chú thiết kế |
| :--- | :--- | :--- | :--- |
| `fct_order_items` | **Transaction Fact** | **1 dòng sản phẩm trong đơn hàng** (`order_item_id`) | Giữ `order_id` làm **Degenerate Dimension**. Lấy `product_cost` từ `products` tại `int_*` để tính `gross_margin`. |
| `fct_order_fulfillment` | **Accumulating Snapshot Fact** | **1 vòng đời đơn hàng** (`order_id`) | Tổng hợp giá trị đơn từ `int_*` (gom `1-N` → `1-1` trước khi nối) và đo khoảng cách thời gian giữa 4 cột mốc. Gắn cờ `has_timestamp_anomaly` nếu vẫn còn lệch sau khi ép UTC. |
| `dim_date` | **Role-Playing Date Dim** | **1 ngày dương lịch** (`YYYYMMDD` dạng integer `date_key`) + 1 dòng đặc biệt `-1` | Đóng 4 vai trò trên `fct_order_fulfillment` (`order_date`, `ship_date`, `delivered_date`, `returned_date`) qua các view/alias hoặc join đa khóa ngoại. |
| `dim_users` | **Conformed Dim** | **1 khách hàng** (`user_id`) + 1 dòng `-1` (`Unknown`) | Chưa áp dụng SCD Type 2 ở Sprint 1A (dành cho Stage 2). |
| `dim_products` | **Conformed Dim (Denormalized)** | **1 sản phẩm** (`product_id`) + 1 dòng `-1` (`Unknown`) | **Quyết định thiết kế:** Gộp (denormalize) `distribution_centers` (`name`) thẳng vào `dim_products` theo chuẩn Star Schema của Kimball để tránh Snowflake join thêm 1 tầng không cần thiết. |

### 3.3. Chiến lược Zero `NULL` Foreign Key
* Tất cả khóa ngoại trỏ về Dimension (`user_sk`, `product_sk`, `*_date_key`) **không được phép chứa `NULL`**.
* Với `dim_date`: các mốc sự kiện chưa xảy ra (ví dụ đơn hàng đang `Processing` chưa có `shipped_at`, `delivered_at`, `returned_at`) sẽ ánh xạ về `date_key = -1` (đại diện cho `'Not Applicable / Pending'`) để báo cáo BI không bị rớt dòng khi lọc.

---

## 4. Quy tắc Defensive Staging & Kế hoạch Reconciliation Tests

### 4.1. Quy tắc làm sạch tầng `stg_*` (1-1 với `raw.*`)
* **`stg_orders`:** Ép kiểu và chuẩn hóa toàn bộ 4 cột mốc thời gian (`created_at`, `shipped_at`, `delivered_at`, `returned_at`) về **UTC** thống nhất; `TRIM` và `NULLIF(..., '')` cho `status`, `gender`; giữ `order_id` làm PK.
* **`stg_order_items`:** Chuẩn hóa 4 cột timestamp về **UTC**; ép kiểu số đo `sale_price`; `NULLIF(TRIM(status), '')`; giữ `id` làm `order_item_id`.
* **`stg_users`:** `NULLIF(TRIM(...), '')` cho các cột phân loại (`gender`, `city`, `state`, `country`, `traffic_source`); ép `created_at` về UTC.
* **`stg_products`:** `NULLIF(TRIM(...), '')` và thay thế bằng `'Unknown'` (hoặc giữ `NULL` ở `stg_*` rồi `COALESCE` ở `dim_products`) cho `brand` (24 dòng) và `name` (2 dòng); giữ `distribution_center_id`.
* **`stg_distribution_centers`:** `NULLIF(TRIM(name), '')` và chuẩn hóa kiểu tọa độ.
* **Source Freshness:** Khai báo cấu hình `freshness` cho nguồn `raw.*` trong file YAML nguồn để theo dõi độ mới dữ liệu.

### 4.2. Kế hoạch 2 Singular Reconciliation Tests (Chứng minh 0 Fan-Out & 0 Silent Row Drop)
1. **Test 1 — Đối soát Transaction Fact (`fct_order_items` vs `stg_order_items`):**
   * So sánh **tổng số dòng** và **tổng `sale_price`** giữa `fct_order_items` và `stg_order_items`. Test chỉ pass khi độ lệch bằng `0`, chứng minh quá trình join với `orders` và `products` **không gây fan-out** và **không làm rớt dòng**.
2. **Test 2 — Đối soát Accumulating Snapshot (`fct_order_fulfillment` vs `stg_orders` & `stg_order_items`):**
   * So sánh **tổng số đơn hàng (`COUNT(*)`)** và **tổng `total_order_revenue`** của `fct_order_fulfillment` với `stg_orders` (về số đơn) và `stg_order_items` (về tổng `sale_price`), chứng minh bước gom nhóm `1-N` → `1-1` ở tầng `int_*` không làm mất đơn hay nhân đôi doanh thu.
