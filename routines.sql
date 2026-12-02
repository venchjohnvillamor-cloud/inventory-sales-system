-- Goshen Mini Mart: stored functions, stored procedures, and triggers
-- Import in phpMyAdmin (XAMPP) AFTER database.sql, migration.sql, and migration2.sql.
-- Select the database inventory_sales_db first, then use the Import tab.
USE inventory_sales_db;

DROP FUNCTION IF EXISTS fn_stock_status;
DROP FUNCTION IF EXISTS fn_item_revenue;
DROP PROCEDURE IF EXISTS sp_stock_in;
DROP PROCEDURE IF EXISTS sp_sales_summary;
DROP TRIGGER IF EXISTS trg_items_no_negative_stock;
DROP TRIGGER IF EXISTS trg_items_price_audit;
DROP TRIGGER IF EXISTS trg_sale_items_check_quantity;

DELIMITER //

-- FUNCTION 1: the stock status of an item
CREATE FUNCTION fn_stock_status(p_qty INT, p_reorder INT) RETURNS VARCHAR(20)
DETERMINISTIC
BEGIN
  IF p_qty <= 0 THEN
    RETURN 'Out of stock';
  ELSEIF p_qty <= p_reorder THEN
    RETURN 'Low stock';
  END IF;
  RETURN 'In stock';
END//

-- FUNCTION 2: total revenue of one item between two dates
CREATE FUNCTION fn_item_revenue(p_item INT, p_from DATE, p_to DATE) RETURNS DECIMAL(12,2)
READS SQL DATA
BEGIN
  DECLARE v_total DECIMAL(12,2);
  SELECT COALESCE(SUM(si.quantity * si.price), 0) INTO v_total
  FROM sale_items si JOIN sales s ON s.id = si.sale_id
  WHERE si.item_id = p_item AND DATE(s.sale_date) BETWEEN p_from AND p_to;
  RETURN v_total;
END//

-- PROCEDURE 1: record a delivery (stock goes up and a stock-in record is saved, all or nothing)
CREATE PROCEDURE sp_stock_in(IN p_item INT, IN p_qty INT, IN p_supplier INT, IN p_user INT)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  IF p_qty <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Quantity must be above zero.';
  END IF;

  START TRANSACTION;
    UPDATE items SET quantity = quantity + p_qty WHERE id = p_item;
    IF ROW_COUNT() = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Item not found.';
    END IF;
    INSERT INTO stock_movements (item_id, type, quantity, supplier_id, user_id)
    VALUES (p_item, 'in', p_qty, NULLIF(p_supplier, 0), p_user);
  COMMIT;
END//

-- PROCEDURE 2: sales summary between two dates
CREATE PROCEDURE sp_sales_summary(IN p_from DATE, IN p_to DATE)
BEGIN
  SELECT COUNT(*) AS receipts, COALESCE(SUM(total_amount), 0) AS revenue
  FROM sales WHERE DATE(sale_date) BETWEEN p_from AND p_to;
END//

-- TRIGGER 1: stock can never go below zero
CREATE TRIGGER trg_items_no_negative_stock BEFORE UPDATE ON items
FOR EACH ROW
BEGIN
  IF NEW.quantity < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Stock cannot go below zero.';
  END IF;
END//

-- TRIGGER 2: write a price change into the audit log
CREATE TRIGGER trg_items_price_audit AFTER UPDATE ON items
FOR EACH ROW
BEGIN
  IF OLD.price <> NEW.price THEN
    INSERT INTO audit_log (user_id, action, detail)
    VALUES (NULL, 'Price change', CONCAT(NEW.name, ': ', OLD.price, ' to ', NEW.price));
  END IF;
END//

-- TRIGGER 3: a sold quantity must be above zero
CREATE TRIGGER trg_sale_items_check_quantity BEFORE INSERT ON sale_items
FOR EACH ROW
BEGIN
  IF NEW.quantity <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Sold quantity must be above zero.';
  END IF;
END//

DELIMITER ;
