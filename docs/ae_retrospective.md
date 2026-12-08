# AE Retrospective & Pattern Playbook (Personal Notes)

> *Nguyên tắc: Chỉ cập nhật sau khi hoàn thành và kiểm chứng xong từng chặng. Ghi lại Pattern, Mental Model và các bẫy đã gặp — không chứa code mẫu dài để tự rèn tư duy.*

---

## Sprint 1A — Part 1: Profiling, CoNVO/ERD & Defensive Staging

### 1. Profiling nhanh trên DuckDB (Thay cho viết hàng chục query rời)
* Dùng **`SUMMARIZE raw.<table_name>`** để quét 1 lần ra toàn bộ `column_type`, `min`, `max`, `approx_unique`, `count`, và `null_percentage`.
* Gom nhiều kiểm tra điều kiện logic trên cùng 1 bảng bằng **`COUNT(*) FILTER (WHERE <condition>)`** trong 1 câu `SELECT` duy nhất.
* Các kiểm tra lặp lại (PK `unique`/`not_null`, FK `relationships`, `accepted_values`) đẩy thẳng vào dbt YAML tests thay vì check tay nhiều lần.

### 2. Bẫy thực tế đã phát hiện & Cách hóa giải
* **Bẫy Múi giờ ở `raw.orders`:**
  * `created_at` là `TIMESTAMP WITH TIME ZONE` (DuckDB hiển thị theo `+07:00`), còn `shipped_at` / `delivered_at` / `returned_at` là `TIMESTAMP` không múi giờ (UTC gốc).
  * Nếu dùng `CAST(created_at AS TIMESTAMP)` sẽ chỉ cắt bỏ nhãn timezone mà **giữ nguyên +7h**, gây ra 7,955 dòng `shipped_at < created_at`.
  * **Pattern chuẩn:** Dùng `timezone('UTC', <col>)` cho cột `TIMESTAMPTZ` để quy đổi đúng về UTC.
* **Không đoán Grain bằng cảm tính:**
  * `orders` và `order_items` có mốc thời gian khác nhau (và `order_items` có 35,872 dòng `shipped_at < created_at` thật). Kiểm chứng số liệu trước khi vẽ ERD giúp chốt đúng `orders` làm nguồn cho **Accumulating Snapshot (`fct_order_fulfillment`)** và `order_items` cho **Transaction Fact (`fct_order_items`)**.
* **Đổi tên PK & Keyword Collision (`sqlfluff RF04`):**
  * Tránh giữ tên cột `id` chung chung ở `stg_*`; đổi rõ thành `<entity>_id` ngay tại Staging để tránh ambiguous column khi join.
  * Tránh đặt alias trùng từ khóa SQL (ví dụ `cost` bị `sqlfluff RF04` cảnh báo → đổi thành `product_cost`).
* **Quy ước Staging YAML:**
  * Không gắn `not_null` cho cột mốc tương lai (`shipped_at`, `delivered_at`, `returned_at`) hoặc cột chưa `COALESCE` ở Staging (`products.brand`, `products.name`).
  * Giữ 1 file `_stg_models.yml` thống nhất trong `staging/` để tránh lỗi `DuplicatePatchPathError`.
