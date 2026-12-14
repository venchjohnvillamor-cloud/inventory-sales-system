CREATE TABLE IF NOT EXISTS categories (
  id SERIAL PRIMARY KEY,
  name VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS suppliers (
  id SERIAL PRIMARY KEY,
  name VARCHAR(100) NOT NULL,
  contact VARCHAR(100),
  address VARCHAR(200)
);

CREATE TABLE IF NOT EXISTS stock_movements (
  id SERIAL PRIMARY KEY,
  item_id INT NOT NULL,
  type VARCHAR(20) NOT NULL CHECK (type IN ('in', 'adjust')),
  quantity INT NOT NULL,
  supplier_id INT NULL,
  reason VARCHAR(100) NULL,
  user_id INT NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (item_id) REFERENCES items(id),
  FOREIGN KEY (supplier_id) REFERENCES suppliers(id),
  FOREIGN KEY (user_id) REFERENCES users(id)
);

-- Turn the categories your items already use into category records
INSERT INTO categories (name)
SELECT DISTINCT category FROM items WHERE category IS NOT NULL AND category <> ''
ON CONFLICT (name) DO NOTHING;