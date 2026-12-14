DROP TRIGGER IF EXISTS trg_items_no_negative_stock ON items;
DROP TRIGGER IF EXISTS trg_items_price_audit ON items;
DROP TRIGGER IF EXISTS trg_sale_items_check_quantity ON sale_items;
DROP FUNCTION IF EXISTS fn_trg_items_no_negative_stock();
DROP FUNCTION IF EXISTS fn_trg_items_price_audit();
DROP FUNCTION IF EXISTS fn_trg_sale_items_check_quantity();
DROP FUNCTION IF EXISTS fn_stock_status(INT, INT);
DROP FUNCTION IF EXISTS fn_item_revenue(INT, DATE, DATE);
DROP PROCEDURE IF EXISTS sp_stock_in(INT, INT, INT, INT);
DROP FUNCTION IF EXISTS sp_sales_summary(DATE, DATE);

-- FUNCTION 1: the stock status of an item
CREATE OR REPLACE FUNCTION fn_stock_status(p_qty INT, p_reorder INT)
RETURNS VARCHAR(20)
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
  IF p_qty <= 0 THEN
    RETURN 'Out of stock';
  ELSIF p_qty <= p_reorder THEN
    RETURN 'Low stock';
  END IF;
  RETURN 'In stock';
END;
$$;

-- FUNCTION 2: total revenue of one item between two dates
CREATE OR REPLACE FUNCTION fn_item_revenue(p_item INT, p_from DATE, p_to DATE)
RETURNS DECIMAL(12,2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
  v_total DECIMAL(12,2);
BEGIN
  SELECT COALESCE(SUM(si.quantity * si.price), 0) INTO v_total
  FROM sale_items si
  JOIN sales s ON s.id = si.sale_id
  WHERE si.item_id = p_item AND s.sale_date::DATE BETWEEN p_from AND p_to;
  RETURN v_total;
END;
$$;

-- PROCEDURE 1: record a delivery (stock goes up and a stock-in record is saved, all or nothing)
CREATE OR REPLACE PROCEDURE sp_stock_in(p_item INT, p_qty INT, p_supplier INT, p_user INT)
LANGUAGE plpgsql
AS $$
BEGIN
  IF p_qty <= 0 THEN
    RAISE EXCEPTION 'Quantity must be above zero.';
  END IF;

  UPDATE items SET quantity = quantity + p_qty WHERE id = p_item;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Item not found.';
  END IF;

  INSERT INTO stock_movements (item_id, type, quantity, supplier_id, user_id)
  VALUES (p_item, 'in', p_qty, NULLIF(p_supplier, 0), p_user);
END;
$$;

-- FUNCTION 3: sales summary between two dates
CREATE OR REPLACE FUNCTION sp_sales_summary(p_from DATE, p_to DATE)
RETURNS TABLE(receipts BIGINT, revenue DECIMAL(12,2))
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
  RETURN QUERY
  SELECT COUNT(*), COALESCE(SUM(total_amount), 0)::DECIMAL(12,2)
  FROM sales
  WHERE sale_date::DATE BETWEEN p_from AND p_to;
END;
$$;

-- TRIGGER 1: stock can never go below zero
CREATE OR REPLACE FUNCTION fn_trg_items_no_negative_stock()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.quantity < 0 THEN
    RAISE EXCEPTION 'Stock cannot go below zero.';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_items_no_negative_stock
BEFORE UPDATE ON items
FOR EACH ROW
EXECUTE FUNCTION fn_trg_items_no_negative_stock();

-- TRIGGER 2: write a price change into the audit log
CREATE OR REPLACE FUNCTION fn_trg_items_price_audit()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF OLD.price <> NEW.price THEN
    INSERT INTO audit_log (user_id, action, detail)
    VALUES (NULL, 'Price change', CONCAT(NEW.name, ': ', OLD.price, ' to ', NEW.price));
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_items_price_audit
AFTER UPDATE ON items
FOR EACH ROW
EXECUTE FUNCTION fn_trg_items_price_audit();

-- TRIGGER 3: a sold quantity must be above zero
CREATE OR REPLACE FUNCTION fn_trg_sale_items_check_quantity()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.quantity <= 0 THEN
    RAISE EXCEPTION 'Sold quantity must be above zero.';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_sale_items_check_quantity
BEFORE INSERT ON sale_items
FOR EACH ROW
EXECUTE FUNCTION fn_trg_sale_items_check_quantity();