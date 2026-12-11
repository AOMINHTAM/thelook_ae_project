# Stage 2 — Design Spec & Trade-off Decisions

> **Trạng thái:** Đã chốt qua PR Review Gate 2.0 (sẵn sàng triển khai Sprint 2A → 2D).  
> **Lưu ý minh bạch:** `raw.events` và `raw.users` trong `warehouse.duckdb` là bản chụp tĩnh đến tháng 01/2024. Toàn bộ kịch bản batch (`Day 0 → Day 3`), dữ liệu đến trễ (`K`, `M`) và thay đổi thuộc tính (`X`, `Y`) là **dữ liệu tổng hợp giả lập** phục vụ kiểm chứng cơ chế kỹ thuật.

---

## 1. Phạm vi & Kịch bản Batch (`Day 0 → Day 3 → Re-run Day 2`)

* **Phạm vi batch:** Chỉ `landing.events` và `landing.users` (`orders`, `order_items`, `inventory_items` giữ nguyên từ `raw.*`).
* **Các mốc ngày (giờ UTC) dựa trên phân bổ thực tế trong `warehouse.duckdb`:**
  * **Day 0 (`2024-01-14` — Bootstrap):** Toàn bộ dữ liệu có `created_at_utc < 2024-01-15` (`2,402,169` events; `99,108` users).
  * **Day 1 (`2024-01-15`):** `16,324` events; `460` users.
  * **Day 2 (`2024-01-16`):** `6,333` events; `432` users.
  * **Day 3 (`2024-01-17`):** `5,962` events; `0` users mới tự nhiên. *(1,175 events thưa thớt sau `2024-01-17` được loại khỏi cửa sổ mô phỏng).*
* **Tham số giả lập đã chốt:**
  * `K = 5` (5 event của Day 1 bị giữ lại, đẩy trễ sang nạp ở Day 3 — **Late-Arriving Fact**).
  * `M = 3` (3 user đăng ký Day 2 có event ở Day 2, nhưng hồ sơ user bị giữ lại sang Day 3 — **Late-Arriving Dimension**).
  * `X = 4` (4 user cũ đổi địa chỉ lần 1 ở Day 2 — **SCD2**).
  * `Y = 2` (2 user đổi địa chỉ ở Day 3 — **SCD2**).

---

## 2. 10 Quyết định Thiết kế Cốt lõi (D1–D10)

### D1. Cột lọc incremental (`_batch_date` vs `created_at_utc`)
* **Lựa chọn:** Lọc theo **`_batch_date = var('run_date')`** (Ingestion Time).
* **Lý do:** `created_at_utc` là Event Time (thời điểm user click). Nếu lọc theo `created_at_utc`, `K = 5` event xảy ra ở Day 1 (`01-15`) nhưng nạp ở Day 3 (`01-17`) sẽ bị bỏ sót vĩnh viễn.

### D2. Vì sao `where created_at > (select max(created_at) from {{ this }})` bị hỏng?
* **Với Late-Arriving Fact:** Cuối Day 2, `max(created_at)` trong `fct_web_events` là `2024-01-16`. Sang Day 3, `K = 5` event trễ mang `created_at = 2024-01-15`. Phép so sánh `01-15 > 01-16` trả về `FALSE` → mất dữ liệu.
* **Với Re-run Day 2 (Idempotency):** Sau Day 3, `max(created_at)` đã lên `2024-01-17`. Khi chạy lại Day 2 (`01-16`), toàn bộ dòng `01-16` đều `< 01-17` → `0` dòng được xử lý.

### D3. Chiến lược Incremental (`fct_web_events`)
* **Lựa chọn:** `materialized = 'incremental'`, `incremental_strategy = 'delete+insert'`, `unique_key = 'event_id'`.
* **Trade-off:** Đảm bảo chạy lại batch Day 2 không bị nhân đôi dòng và xử lý tốt trường hợp cùng `event_id` được gửi lại để cập nhật. Đổi lại, nếu một batch sửa lỗi bằng cách *rút bớt* `event_id` cũ, `unique_key` sẽ không tự xóa dòng bị rút (chỉ xóa theo phân vùng `_batch_date` mới dọn sạch được), và tốn chi phí dò khóa `event_id` trên 2.43M dòng.

### D4. Xử lý Late-Arriving Dimension (`Inferred Member` + Dual Dimension)
* **Lựa chọn:** **Cách 1 — Inferred Member** tại `dim_users` (Current), kết hợp tách riêng `dim_users_history` (SCD2).
* **Cơ chế hoạt động:**
  * `fct_web_events` nối với `dim_users` (Current) bằng `user_sk = md5(cast(user_id as varchar))` cố định.
  * Cuối Day 2, `dim_users` phát hiện `M = 3` `user_id` có trong `events` nhưng chưa có trong `users`, tự tạo 3 dòng giữ chỗ (`is_inferred = true`, `city/state/country = 'Unknown'`). Nhờ `user_sk` chỉ băm từ `user_id`, `fct_web_events` nối bình thường và không mất dòng nào.
  * Sang Day 3, khi 3 user thật về `landing.users`, `dim_users` tự động ghi đè thông tin thật (`is_inferred = false`) với **cùng `user_sk`** → `fct_web_events` tự thấy thông tin đúng mà không cần quét/chạy lại bảng Fact `2.43M` dòng.
  * `users_snapshot` và `dim_users_history` chỉ đọc user thật từ `landing.users`, giữ tinh khiết 100% không lẫn dòng giữ chỗ.

### D5. Tách biệt `Guest` vs `Late/Missing User`
* **Quy ước 2 mã sentinel riêng trên `dim_users` và `dim_users_history`:**
  * `'-1'`: `Guest / Anonymous` (khi `events.user_id IS NULL` — `1,125,671` dòng gốc).
  * `'-2'`: `Unknown / Missing Registered User` (fallback hệ thống khi có `user_id` nhưng không khớp bất kỳ bản ghi nào).

### D6. Chiến lược Snapshot SCD2 (`timestamp` vs `check`)
* **Lựa chọn:** `strategy = 'timestamp'`, `updated_at = '_updated_at_utc'` (thời gian nghiệp vụ năm `2024` do bộ giả lập gắn vào).
* **Lý do & Trade-off:** `strategy = 'check'` lấy giờ máy lúc chạy (`2026`) làm `dbt_valid_from`, khiến câu join Point-in-Time (`event_time >= dbt_valid_from and event_time < dbt_valid_to`) với event năm `2024` trả về `0` dòng. Trade-off của `timestamp` là nguồn/bộ giả lập bắt buộc phải tăng `_updated_at_utc` mỗi khi đổi thuộc tính.

### D7. Phân loại thuộc tính SCD (`15` cột của `users`)
* **SCD 0 (Cố định):** `user_id` (Natural Key), `created_at_utc`, `traffic_source`, `gender`.
* **SCD 1 (Ghi đè, không lưu lịch sử):** `age` (cấm đưa vào SCD2 vì tăng mỗi năm gây phình bảng vô ích), các cột PII (`first_name`, `last_name`, `email`, `street_address` sau khi che).
* **SCD 2 (Theo dõi lịch sử trong `users_snapshot` & `dim_users_history`):** `country`, `state`, `city`, `postal_code`.
* **SCD 3 (Minh họa trước/sau trên cùng 1 dòng tại `dim_users`):** Cặp `current_country` & `previous_country` (hoặc `current_city` & `previous_city`).

### D8. PII Masking & Bảo mật
* **Tầng áp dụng:** `stg_users` (che ngay từ gốc trước khi đi vào snapshot và marts), dùng Custom Macro `adapter.dispatch` với `sha256` + `salt` lấy từ `env_var('PII_SALT', 'dev_default_salt')`.
* **Cột che:** `email`, `first_name`, `last_name`, `street_address` (đưa `email_hashed` lên `dim_users` nếu cần đếm email duy nhất mà không lộ PII).
* **Lưu ý:** `raw.users` có `15,989` email bị trùng, nên `email_hashed` chỉ để ẩn danh, tuyệt đối không dùng làm khóa.

### D9. Model Contracts (`contract: { enforced: true }`) & `on_schema_change`
* **4 bảng Mart áp dụng `contract: { enforced: true }`:** `dim_users`, `dim_products`, `dim_event_context`, và `fct_web_events`.
* **`on_schema_change` cho `fct_web_events`:** `append_new_columns` (kết hợp `contract: { enforced: true }` để cho phép thêm cột mới đã khai báo trong contract nhưng chặn xóa/đổi kiểu cột ngoài ý muốn; `dbt-core` không cho phép `sync_all_columns` đi cùng `contract: enforced`).

### D10. Idempotency của `dbt snapshot` & Xử lý khi quá khứ sai
* **Khi chạy lại (retry) nguyên vẹn Day 2 sau Day 3:** Nhờ `strategy = 'timestamp'`, mọi bản ghi Day 2 (`01-16`) đều không lớn hơn `dbt_valid_from` hiện hành (`01-16` hoặc `01-17`) nên `dbt snapshot` tự bỏ qua (**no-op, an toàn, không duplicate**).
* **Khi cần sửa dữ liệu sai của quá khứ (Restate):** `dbt snapshot` không có `is_incremental()` hay `delete+insert` theo `_batch_date`. Quy trình vận hành bắt buộc là Rollback snapshot về cuối Day 1 (`dbt_valid_from >= '2024-01-16'`) rồi Replay tuần tự `Day 2 → Day 3`.

---

## 3. Tác động lên Stage 1 (`fct_order_items` & `fct_order_fulfillment`)

* **Vấn đề:** Nếu `dim_users` chuyển trực tiếp sang chứa nhiều dòng lịch sử SCD2 cho cùng 1 `user_id`, phép `LEFT JOIN dim_users ON user_id` của Stage 1 sẽ biến thành `1-N` và gây **fan-out** (nhân bản dòng đơn hàng & thổi phồng doanh thu, làm nổ test đối soát).
* **Phương án chốt — Current + History Dual Dimension:**
  * **`dim_users`:** Chỉ giữ bản ghi hiện tại (`is_current = true` + dòng Inferred Member + 2 sentinel `'-1'`, `'-2'`) → đảm bảo `1` dòng / `1` `user_id`, giữ nguyên 100% sự ổn định cho `fct_order_items`, `fct_order_fulfillment` và `fct_web_events`.
  * **`dim_users_history`:** Chứa toàn bộ phiên bản SCD2 từ `users_snapshot` (+ 2 sentinel) để phục vụ truy vấn **Point-in-Time (`AS OF`)**.

---

## 4. Bảng Đối soát Số dòng Kỳ vọng (`K=5, M=3, X=4, Y=2`)

> Các mốc tính **tích lũy trong DB** sau mỗi bước chạy tuần tự `Day 0 → Day 1 → Day 2 → Day 3 → Re-run Day 2`.

| Bảng | Day 0 (`2024-01-14`) | Day 1 (`2024-01-15`) | Day 2 (`2024-01-16`) | Day 3 (`2024-01-17`) | Re-run Day 2 (`2024-01-16`) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| `landing.events` *(tích lũy batch)* | `2,402,169` | `2,418,488` | `2,424,821` | `2,430,788` | `2,430,788` |
| `fct_web_events` | `2,402,169` | `2,418,488` | `2,424,821` | `2,430,788` | `2,430,788` |
| `landing.users` *(tích lũy bản gửi tới)* | `99,108` | `99,568` | `100,001` | `100,006` | `100,006` |
| `users_snapshot` *(SCD2)* | `99,108` | `99,568` | `100,001` | `100,006` | `100,006` |
| `dim_users` *(Current + Inferred + 2 sentinel)* | `99,110` | `99,570` | `100,002` | `100,002` | `100,002` |
| `dim_users_history` *(SCD2 + 2 sentinel)* | `99,110` | `99,570` | `100,003` | `100,008` | `100,008` |
