use serde::{Deserialize, Serialize};
use std::borrow::Cow;
use std::fs;
use std::hint::black_box;
use std::time::Instant;

#[derive(Deserialize, Serialize)]
#[allow(non_snake_case)]
struct UserProfile {
    id: i64,
    username: String,
    displayName: String,
    email: Option<String>,
    followers: isize,
    following: isize,
    score: f64,
    isVerified: bool,
}

#[derive(Deserialize, Serialize)]
struct SharedPrefixMetrics {
    user_profile_id: i64,
    user_profile_lv: isize,
    user_profile_xp: isize,
    user_created_at: i64,
    user_updated_at: i64,
    user_deleted_at: i64,
    user_session_id: String,
    user_country_cd: String,
    metric_value_p50: f64,
    metric_value_p90: f64,
    metric_value_p95: f64,
    metric_value_p99: f64,
    metric_count_ok: isize,
    metric_count_er: isize,
    metric_count_to: isize,
    metric_count_rt: isize,
}

#[derive(Deserialize, Serialize)]
#[allow(non_snake_case)]
struct OrderItem {
    sku: String,
    name: String,
    quantity: isize,
    unitPrice: f64,
    discount: Option<f64>,
}

#[derive(Deserialize)]
#[allow(non_snake_case)]
struct OrderItemZC<'a> {
    #[serde(borrow)]
    sku: Cow<'a, str>,
    #[serde(borrow)]
    name: Cow<'a, str>,
    quantity: isize,
    unitPrice: f64,
    discount: Option<f64>,
}

#[derive(Deserialize, Serialize)]
#[allow(non_snake_case)]
struct OrderRecord {
    order_id: i64,
    status: String,
    totalAmount: f64,
    currency: String,
    express: bool,
    items: Vec<OrderItem>,
    note: Option<String>,
}

#[derive(Deserialize)]
#[allow(non_snake_case)]
struct OrderRecordZC<'a> {
    order_id: i64,
    #[serde(borrow)]
    status: Cow<'a, str>,
    totalAmount: f64,
    #[serde(borrow)]
    currency: Cow<'a, str>,
    express: bool,
    #[serde(borrow)]
    items: Vec<OrderItemZC<'a>>,
    #[serde(borrow)]
    note: Option<Cow<'a, str>>,
}

#[derive(Deserialize, Serialize)]
#[allow(non_snake_case)]
struct FeedResponse {
    requestId: String,
    timestamp: i64,
    totalCount: isize,
    hasMore: bool,
    orders: Vec<OrderRecord>,
}

#[derive(Deserialize)]
#[allow(non_snake_case)]
struct FeedResponseZC<'a> {
    #[serde(borrow)]
    requestId: Cow<'a, str>,
    timestamp: i64,
    totalCount: isize,
    hasMore: bool,
    #[serde(borrow)]
    orders: Vec<OrderRecordZC<'a>>,
}

#[derive(Deserialize, Serialize)]
#[allow(non_snake_case)]
struct SparseItem {
    id: i64,
    name: String,
    price: f64,
    inStock: bool,
}

#[derive(Deserialize)]
#[allow(non_snake_case)]
struct SparseItemZC<'a> {
    id: i64,
    #[serde(borrow)]
    name: Cow<'a, str>,
    price: f64,
    inStock: bool,
}

fn format_row(name: &str, bytes_len: usize, iters: usize, ms: f64) {
    let total_mb = (bytes_len * iters) as f64 / (1024.0 * 1024.0);
    let mbs = total_mb / (ms / 1000.0);
    let size_kb = bytes_len as f64 / 1024.0;
    println!(
        "{:<28} | {:>6.2} KB | {:>7} | {:>7.2} ms ({:>5.0} MB/s)",
        name, size_kb, iters, ms, mbs
    );
}

fn bench_decode<T, F>(name: &str, bytes: &[u8], iters: usize, mut f: F)
where
    F: FnMut(&[u8]) -> isize,
{
    let warmup = (iters / 20).clamp(3, 50);
    for _ in 0..warmup {
        black_box(f(black_box(bytes)));
    }
    let start = Instant::now();
    let mut sink: isize = 0;
    for _ in 0..iters {
        sink = sink.wrapping_add(f(black_box(bytes)));
    }
    let ms = start.elapsed().as_secs_f64() * 1000.0;
    black_box(sink);
    format_row(name, bytes.len(), iters, ms);
}

fn bench_encode<T: Serialize>(name: &str, value: &T, iters: usize) {
    let sample = sonic_rs::to_vec(value).unwrap();
    let out_len = sample.len();
    let warmup = (iters / 20).clamp(3, 50);
    for _ in 0..warmup {
        let out = sonic_rs::to_vec(black_box(value)).unwrap();
        black_box(out.len());
    }
    let start = Instant::now();
    let mut sink: usize = 0;
    for _ in 0..iters {
        let out = sonic_rs::to_vec(black_box(value)).unwrap();
        sink = sink.wrapping_add(out.len());
    }
    let ms = start.elapsed().as_secs_f64() * 1000.0;
    black_box(sink);
    format_row(name, out_len, iters, ms);
}

fn main() {
    let dir = std::env::args()
        .nth(1)
        .unwrap_or_else(|| "../fixtures".to_string());

    let small = fs::read(format!("{dir}/small.json")).expect("read small.json");
    let shared = fs::read(format!("{dir}/shared_prefix.json")).expect("read shared_prefix.json");
    let medium = fs::read(format!("{dir}/medium_feed.json")).expect("read medium_feed.json");
    let large = fs::read(format!("{dir}/large_array.json")).expect("read large_array.json");
    let sparse = fs::read(format!("{dir}/sparse.json")).expect("read sparse.json");

    println!("sonic-rs Release Benchmark (aarch64-apple-darwin NEON, target-cpu=native)");
    println!("{}", "-".repeat(80));
    println!(
        "{:<28} | {:>9} | {:>7} | {}",
        "Benchmark", "Size", "Iters", "sonic-rs"
    );
    println!("{}", "-".repeat(80));

    bench_decode::<UserProfile, _>("Small Struct (owned)", &small, 100_000, |b| {
        let u: UserProfile = sonic_rs::from_slice(b).unwrap();
        u.id as isize + u.followers + u.username.len() as isize
    });
    bench_decode::<SharedPrefixMetrics, _>("Shared-Prefix (16 keys)", &shared, 50_000, |b| {
        let m: SharedPrefixMetrics = sonic_rs::from_slice(b).unwrap();
        m.user_profile_id as isize + m.metric_count_ok + m.user_session_id.len() as isize
    });
    bench_decode::<FeedResponse, _>("Medium Feed (owned)", &medium, 3_000, |b| {
        let f: FeedResponse = sonic_rs::from_slice(b).unwrap();
        f.orders.len() as isize + f.totalCount + f.requestId.len() as isize
    });
    bench_decode::<FeedResponseZC, _>("Medium Feed (ZeroCopy)", &medium, 3_000, |b| {
        let f: FeedResponseZC = sonic_rs::from_slice(b).unwrap();
        f.orders.len() as isize + f.totalCount + f.requestId.len() as isize
    });
    bench_decode::<Vec<OrderItem>, _>("Large Array (5k owned)", &large, 150, |b| {
        let items: Vec<OrderItem> = sonic_rs::from_slice(b).unwrap();
        items.len() as isize
            + items.first().map(|x| x.quantity).unwrap_or(0)
            + items.last().map(|x| x.sku.len() as isize).unwrap_or(0)
    });
    bench_decode::<Vec<OrderItemZC>, _>("Large Array (5k ZeroCopy)", &large, 150, |b| {
        let items: Vec<OrderItemZC> = sonic_rs::from_slice(b).unwrap();
        items.len() as isize
            + items.first().map(|x| x.quantity).unwrap_or(0)
            + items.last().map(|x| x.sku.len() as isize).unwrap_or(0)
    });
    bench_decode::<Vec<OrderItemZC>, _>("Large Array (5k unchecked)", &large, 150, |b| {
        let items: Vec<OrderItemZC> = unsafe { sonic_rs::from_slice_unchecked(b).unwrap() };
        items.len() as isize
            + items.first().map(|x| x.quantity).unwrap_or(0)
            + items.last().map(|x| x.sku.len() as isize).unwrap_or(0)
    });
    bench_decode::<Vec<SparseItem>, _>("Sparse Proj (1.5k owned)", &sparse, 150, |b| {
        let items: Vec<SparseItem> = sonic_rs::from_slice(b).unwrap();
        items.len() as isize + items.first().map(|x| x.id as isize).unwrap_or(0)
    });
    bench_decode::<Vec<SparseItemZC>, _>("Sparse Proj (1.5k ZeroCopy)", &sparse, 150, |b| {
        let items: Vec<SparseItemZC> = sonic_rs::from_slice(b).unwrap();
        items.len() as isize + items.first().map(|x| x.id as isize).unwrap_or(0)
    });

    println!("{}", "-".repeat(80));
    println!("sonic-rs Encode Benchmark");
    println!("{}", "-".repeat(80));

    let u: UserProfile = sonic_rs::from_slice(&small).unwrap();
    let m: SharedPrefixMetrics = sonic_rs::from_slice(&shared).unwrap();
    let f: FeedResponse = sonic_rs::from_slice(&medium).unwrap();
    let items: Vec<OrderItem> = sonic_rs::from_slice(&large).unwrap();

    bench_encode("Encode Small Struct", &u, 100_000);
    bench_encode("Encode Shared-Prefix (16)", &m, 50_000);
    bench_encode("Encode Medium Feed", &f, 3_000);
    bench_encode("Encode Large Array (5k)", &items, 150);
    println!("{}", "-".repeat(80));
}
