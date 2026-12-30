# Bài tập 1: Khắc phục lỗi Scrape Metrics

* **Môn học:** [BE-105] DevOps
* **Session:** 13 - Giám sát hệ thống với Prometheus
* **Học viên:** sonledev

## Lỗi

`State: DOWN`, `Error: connection refused` khi Prometheus cào `localhost:8080`.

## 1. `localhost` trỏ về đâu?

Prometheus chạy trong Docker, Backend chạy trên Host. `localhost` trong cấu hình của Prometheus là **chính container Prometheus**, không phải máy Host. Trong container đó không có gì nghe ở cổng 8080 nên bị `connection refused`.

## 2. Cấu hình đã sửa

File [`prometheus.yml`](prometheus.yml):

```yaml
scrape_configs:
  - job_name: 'backend'
    metrics_path: /actuator/prometheus
    static_configs:
      - targets: ['host.docker.internal:8080']
```

`host.docker.internal` là tên của máy Host nhìn từ trong container. Docker Desktop có sẵn tên này. Trên Linux phải tự khai báo trong [`docker-compose.yml`](docker-compose.yml):

```yaml
extra_hosts:
  - "host.docker.internal:host-gateway"
```

Cách khác: ghi thẳng IP của VPS, ví dụ `targets: ['203.0.113.10:8080']`.

Trên VPS Linux cần xem thêm hai chỗ:

- Backend phải nghe ở `0.0.0.0`. Nếu chỉ nghe ở `127.0.0.1` thì container không gọi tới được.
- Nếu bật UFW, cần cho mạng Docker vào cổng 8080, ví dụ `sudo ufw allow from 172.16.0.0/12 to any port 8080 proto tcp`.

## 3. Bẫy: endpoint của Spring Boot

Prometheus mặc định gọi `/metrics`. Spring Boot (Actuator + `micrometer-registry-prometheus`) để số liệu ở **`/actuator/prometheus`**, nên **bắt buộc phải có `metrics_path: /actuator/prometheus`**. Chỉ sửa `targets` mà quên dòng này thì lỗi đổi từ `connection refused` sang `404`, target vẫn DOWN.

## Kiểm tra

`./test.sh` chạy một app Spring Boot thật ([`backend/`](backend)) bằng `java -jar` trên máy Host, và Prometheus thật trong Docker. Cần Java 17.

| Cấu hình | Kết quả thật |
|---|---|
| Cũ: `localhost:8080` | DOWN, `dial tcp [::1]:8080: connect: connection refused` |
| Sửa `targets`, quên `metrics_path` | DOWN, `server returned HTTP status 404` |
| Bản nộp | **UP** |

Đầy đủ ở [`test-output.txt`](test-output.txt). Đã chạy trên Windows + Docker Desktop. **Chưa thử** trên VPS Linux thật, nên phần UFW và `0.0.0.0` ở trên là lưu ý, chưa có kết quả chạy.
