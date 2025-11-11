## Portable Elasticsearch (Docker Compose & Slurm/udocker)

Repo này cung cấp 2 cách chạy Elasticsearch: (1) bằng Docker Compose trên máy cá nhân, và (2) bằng Makefile dùng udocker trên cụm Slurm. 

### Yêu cầu chung

- Linux, Bash shell
- Tạo file `.env` ở thư mục gốc repo (xem ví dụ bên dưới)
- Nếu chạy Docker Compose: cần Docker và Docker Compose
- Nếu chạy trên Slurm: không cần Docker, script sẽ tự cài udocker khi cần

### Tạo file .env (ví dụ)

```bash
# Phiên bản Elasticsearch và cấu hình bảo mật
ELASTIC_VERSION=8.13.4
ELASTIC_SECURITY=true
ELASTIC_PASSWORD=changeme

# Tên container và port (9200 trong container sẽ map ra ngoài qua biến này)
CONTAINER_NAME=elastic_stack
ELASTIC_PORT=9200

# Dành cho test Python (xem phần Kiểm tra)
ELASTIC_USERNAME=elastic
```

Lưu ý:
- Nếu ELASTIC_SECURITY=true, username mặc định là elastic và password là ELASTIC_PASSWORD.
- Với Docker Compose, Kibana sẽ mở ở cổng 5601.

---

## Cách 1: Chạy bằng Docker Compose (local)

1) Kiểm tra đã có Docker + Docker Compose.

2) Đảm bảo đã tạo file `.env` như ví dụ ở trên.

3) Khởi chạy stack:

```bash
docker compose up -d
```

4) Kiểm tra Elasticsearch:

```bash
# Không bật security
curl http://localhost:${ELASTIC_PORT}

# Nếu bật security (ELASTIC_SECURITY=true)
curl -u ${ELASTIC_USERNAME}:${ELASTIC_PASSWORD} http://localhost:${ELASTIC_PORT}
```

5) Truy cập Kibana: http://localhost:5601 (nếu bật security, đăng nhập user elastic với password ở .env).

6) Dừng và xóa stack khi cần:

```bash
docker compose down
```

---

## Cách 2: Chạy trên Slurm bằng udocker (qua Makefile)

Makefile đã cung cấp các lệnh tiện dụng. Không cần Docker trên compute node; udocker sẽ được cài tự động nếu chưa có.

- Cài udocker (lần đầu):

```bash
make install-udocker
```

- Submit job Elasticsearch lên Slurm:

```bash
make submit
```

- Xem trạng thái job và log:

```bash
make status   # trạng thái trong hàng đợi
make logs     # tail -f log của job hiện tại
```

- Lấy thông tin kết nối (hostname, port, URL, thông tin đăng nhập nếu có):

```bash
make login
```

- Kiểm tra nhanh:

```bash
make info     # in trạng thái nhanh + hiển thị thông tin truy cập
make test     # thử gọi HTTP tới ES đang chạy (có xét security)
```

- Dừng job và dọn dẹp:

```bash
make stop
make clean
```

Gợi ý SSH tunnel (từ máy local để truy cập ES chạy trên compute node):

```bash
ssh -L ${ELASTIC_PORT}:<HOSTNAME_TU_MAKE_login>:${ELASTIC_PORT} <username>@<cluster_login_node>

# Sau đó có thể truy cập từ máy local
curl http://localhost:${ELASTIC_PORT}
```

Thông số Slurm mặc định trong `run_elasticsearch.sbatch`:

```bash
#SBATCH --time=24:00:00
#SBATCH --mem=8G
#SBATCH --cpus-per-task=4
```

Data của mỗi job được lưu dưới `${HOME}/tmp/volumes/elasticsearch_${SLURM_JOB_ID}`.

---

## Kiểm tra bằng Python (tùy chọn)

1) Cài thư viện:

```bash
pip install -r requirement.txt
```

2) Đảm bảo `.env` có các biến sau (phù hợp với nơi bạn chạy ES):

```bash
ELASTIC_PORT=9200
ELASTIC_USERNAME=elastic
ELASTIC_PASSWORD=changeme
```

3) Chạy test mẫu (sẽ tạo index, index một số document, tìm kiếm DSL và vector):

```bash
pytest test_index_es.py
```

Lưu ý: Bộ test hiện tại luôn dùng basic auth, nên hãy để `ELASTIC_SECURITY=true` và đặt `ELASTIC_USERNAME/PASSWORD` tương ứng.

Tham khảo thêm: https://www.elastic.co/docs/reference/elasticsearch/clients/python/getting-started

---

## Troubleshooting

- Không truy cập được ES:
	- Kiểm tra port có đúng và có bị chiếm không
	- Nếu dùng Slurm: `make status`, `make logs` để xem log
	- Với security bật: thử lại bằng `curl -u elastic:...`

- Kibana không vào được: chờ vài chục giây sau khi ES lên; kiểm tra logs của container.

- Phiên bản client Python: file `requirement.txt` ghim `elasticsearch==7.13.4`. Nếu dùng Elasticsearch 8.x, các API cơ bản vẫn hoạt động theo test mẫu; nếu cần tính năng nâng cao của 8.x, cân nhắc nâng cấp client tương ứng.


