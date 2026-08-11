-- 42_app_workload.sql — a realistic e-commerce application workload
-- Schema: users, products, orders, order_items, reviews, tags + m2m, with
-- indexes on the join and filter columns. Queries are the kind a real app
-- issues: revenue rollups, per-user history, category analytics, review
-- stats, repeat-customer detection, and correlated EXISTS/NOT EXISTS / IN
-- subqueries. Everything here is output-identical to the system sqlite3.
CREATE TABLE users(id INTEGER PRIMARY KEY, name TEXT, email TEXT, joined TEXT);
CREATE TABLE products(id INTEGER PRIMARY KEY, name TEXT, category TEXT, price REAL, stock INTEGER);
CREATE TABLE orders(id INTEGER PRIMARY KEY, user_id INTEGER, created TEXT);
CREATE TABLE order_items(order_id INTEGER, product_id INTEGER, qty INTEGER, price REAL);
CREATE TABLE reviews(product_id INTEGER, user_id INTEGER, rating INTEGER, comment TEXT, created TEXT);
CREATE TABLE tags(id INTEGER PRIMARY KEY, name TEXT);
CREATE TABLE product_tags(product_id INTEGER, tag_id INTEGER);
CREATE INDEX idx_orders_user ON orders(user_id);
CREATE INDEX idx_items_order ON order_items(order_id);
CREATE INDEX idx_items_product ON order_items(product_id);
CREATE INDEX idx_reviews_product ON reviews(product_id);
CREATE INDEX idx_products_cat ON products(category);
INSERT INTO users VALUES (1, 'alice', 'a@x.io', '2024-01-05');
INSERT INTO users VALUES (2, 'bob', 'b@x.io', '2024-02-11');
INSERT INTO users VALUES (3, 'carol', 'c@x.io', '2024-03-20');
INSERT INTO users VALUES (4, 'dave', 'd@x.io', '2024-05-02');
INSERT INTO users VALUES (5, 'erin', 'e@x.io', '2024-07-19');
INSERT INTO users VALUES (6, 'frank', 'f@x.io', '2024-09-30');
INSERT INTO products VALUES (1, 'laptop', 'Electronics', 999.99, 25);
INSERT INTO products VALUES (2, 'monitor', 'Electronics', 299.50, 40);
INSERT INTO products VALUES (3, 'keyboard', 'Electronics', 79.99, 100);
INSERT INTO products VALUES (4, 'mouse', 'Electronics', 24.99, 150);
INSERT INTO products VALUES (5, 'desk', 'Furniture', 349.00, 10);
INSERT INTO products VALUES (6, 'chair', 'Furniture', 189.99, 30);
INSERT INTO products VALUES (7, 'lamp', 'Furniture', 45.50, 60);
INSERT INTO products VALUES (8, 'shirt', 'Apparel', 29.99, 200);
INSERT INTO products VALUES (9, 'jeans', 'Apparel', 59.99, 80);
INSERT INTO products VALUES (10, 'jacket', 'Apparel', 129.00, 35);
INSERT INTO products VALUES (11, 'book', 'Media', 19.99, 500);
INSERT INTO products VALUES (12, 'vinyl', 'Media', 24.99, 90);
INSERT INTO products VALUES (13, 'headphones', 'Electronics', 89.99, 75);
INSERT INTO products VALUES (14, 'tablet', 'Electronics', 499.00, 20);
INSERT INTO orders VALUES (1, 1, '2024-06-01');
INSERT INTO orders VALUES (2, 1, '2024-07-15');
INSERT INTO orders VALUES (3, 2, '2024-06-20');
INSERT INTO orders VALUES (4, 3, '2024-08-01');
INSERT INTO orders VALUES (5, 3, '2024-09-12');
INSERT INTO orders VALUES (6, 3, '2024-10-25');
INSERT INTO orders VALUES (7, 4, '2024-08-30');
INSERT INTO orders VALUES (8, 5, '2024-09-01');
INSERT INTO orders VALUES (9, 5, '2024-11-11');
INSERT INTO orders VALUES (10, 6, '2024-12-01');
INSERT INTO order_items VALUES (1, 1, 1, 999.99);
INSERT INTO order_items VALUES (1, 13, 1, 89.99);
INSERT INTO order_items VALUES (2, 2, 2, 299.50);
INSERT INTO order_items VALUES (3, 5, 1, 349.00);
INSERT INTO order_items VALUES (3, 6, 4, 189.99);
INSERT INTO order_items VALUES (4, 3, 1, 79.99);
INSERT INTO order_items VALUES (4, 4, 1, 24.99);
INSERT INTO order_items VALUES (5, 14, 1, 499.00);
INSERT INTO order_items VALUES (6, 8, 3, 29.99);
INSERT INTO order_items VALUES (6, 9, 2, 59.99);
INSERT INTO order_items VALUES (6, 10, 1, 129.00);
INSERT INTO order_items VALUES (7, 11, 5, 19.99);
INSERT INTO order_items VALUES (7, 12, 2, 24.99);
INSERT INTO order_items VALUES (8, 7, 1, 45.50);
INSERT INTO order_items VALUES (9, 1, 1, 999.99);
INSERT INTO order_items VALUES (10, 6, 2, 189.99);
INSERT INTO order_items VALUES (10, 7, 1, 45.50);
INSERT INTO order_items VALUES (10, 8, 4, 29.99);
INSERT INTO reviews VALUES (1, 1, 5, 'fast and reliable', '2024-06-10');
INSERT INTO reviews VALUES (1, 3, 4, 'great value', '2024-08-05');
INSERT INTO reviews VALUES (2, 1, 4, 'crisp', '2024-07-20');
INSERT INTO reviews VALUES (3, 4, 3, 'ok', '2024-08-03');
INSERT INTO reviews VALUES (5, 2, 5, 'sturdy', '2024-06-25');
INSERT INTO reviews VALUES (6, 6, 4, 'comfortable', '2024-12-05');
INSERT INTO reviews VALUES (8, 3, 2, 'shrank', '2024-10-26');
INSERT INTO reviews VALUES (9, 3, 4, 'fits well', '2024-09-15');
INSERT INTO reviews VALUES (11, 4, 5, 'page turner', '2024-09-01');
INSERT INTO reviews VALUES (13, 1, 5, 'noise cancelling is great', '2024-06-11');
INSERT INTO reviews VALUES (14, 3, 4, 'fast tablet', '2024-09-20');
INSERT INTO tags VALUES (1, 'top-seller');
INSERT INTO tags VALUES (2, 'new');
INSERT INTO tags VALUES (3, 'discounted');
INSERT INTO product_tags VALUES (1, 1);
INSERT INTO product_tags VALUES (5, 3);
INSERT INTO product_tags VALUES (6, 1);
INSERT INTO product_tags VALUES (13, 1);
INSERT INTO product_tags VALUES (14, 2);
-- top products by revenue
SELECT p.name, SUM(oi.qty * oi.price) AS revenue FROM products p JOIN order_items oi ON oi.product_id = p.id GROUP BY p.id ORDER BY revenue DESC LIMIT 5;
-- per-user order totals (app dashboard)
SELECT u.name, COUNT(DISTINCT o.id) AS orders, COALESCE(SUM(oi.qty * oi.price), 0) AS total FROM users u LEFT JOIN orders o ON o.user_id = u.id LEFT JOIN order_items oi ON oi.order_id = o.id GROUP BY u.id ORDER BY u.id;
-- repeat customers: users with more than one order
SELECT u.name, COUNT(o.id) FROM users u JOIN orders o ON o.user_id = u.id GROUP BY u.id HAVING COUNT(o.id) > 1 ORDER BY u.name;
-- category revenue share
SELECT p.category, ROUND(SUM(oi.qty * oi.price), 2) AS revenue, COUNT(*) AS items FROM products p JOIN order_items oi ON oi.product_id = p.id GROUP BY p.category ORDER BY revenue DESC;
-- average rating per category (only categories with reviews)
SELECT p.category, ROUND(AVG(r.rating), 2) AS avg_rating, COUNT(*) AS n FROM products p JOIN reviews r ON r.product_id = p.id GROUP BY p.category ORDER BY avg_rating DESC;
-- products with above-average rating (correlated subquery)
SELECT name, category FROM products WHERE (SELECT AVG(rating) FROM reviews WHERE product_id = products.id) > (SELECT AVG(rating) FROM reviews) ORDER BY name;
-- users who bought AND reviewed the same product
SELECT DISTINCT u.name, p.name FROM users u JOIN order_items oi ON oi.order_id IN (SELECT id FROM orders WHERE user_id = u.id) JOIN products p ON p.id = oi.product_id JOIN reviews r ON r.product_id = p.id AND r.user_id = u.id ORDER BY u.name, p.name;
-- products never reviewed (NOT EXISTS)
SELECT name FROM products WHERE NOT EXISTS (SELECT 1 FROM reviews WHERE product_id = products.id) ORDER BY name;
-- electronics buyers (EXISTS with a join subquery)
SELECT DISTINCT u.name FROM users u WHERE EXISTS (SELECT 1 FROM orders o JOIN order_items oi ON oi.order_id = o.id JOIN products p ON p.id = oi.product_id WHERE o.user_id = u.id AND p.category = 'Electronics') ORDER BY u.name;
-- tagged top-sellers with their revenue
SELECT p.name, t.name AS tag, SUM(oi.qty * oi.price) AS revenue FROM products p JOIN product_tags pt ON pt.product_id = p.id JOIN tags t ON t.id = pt.tag_id JOIN order_items oi ON oi.product_id = p.id WHERE t.name = 'top-seller' GROUP BY p.id ORDER BY revenue DESC;
-- month-by-month order totals (scalar subquery per month value)
SELECT substr(created, 1, 7) AS ym, COUNT(*) AS n FROM orders GROUP BY ym ORDER BY ym;
-- low-stock category items (scalar subquery against category average)
SELECT name, stock FROM products WHERE stock < (SELECT AVG(stock) FROM products WHERE category = products.category) ORDER BY name;
-- order sizes (items + line total per order)
SELECT o.id, u.name, COUNT(oi.product_id) AS items, ROUND(SUM(oi.qty * oi.price), 2) AS total FROM orders o JOIN users u ON u.id = o.user_id JOIN order_items oi ON oi.order_id = o.id GROUP BY o.id ORDER BY total DESC;
-- reviewer loyalty: users whose review count exceeds their order count
SELECT u.name, COUNT(DISTINCT r.product_id) AS reviewed FROM users u JOIN reviews r ON r.user_id = u.id GROUP BY u.id HAVING COUNT(DISTINCT r.product_id) > (SELECT COUNT(*) FROM orders WHERE user_id = u.id) ORDER BY u.name;
-- cleanup
DROP TABLE product_tags;
DROP TABLE tags;
DROP TABLE reviews;
DROP TABLE order_items;
DROP TABLE orders;
DROP TABLE products;
DROP TABLE users;
SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%';
