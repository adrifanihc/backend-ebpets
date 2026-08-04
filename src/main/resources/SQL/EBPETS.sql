-- Eliminar Base de DAtos
drop database ebpets;

-- =========================================
-- BASE DE DATOS
-- =========================================
CREATE DATABASE EBPETS;

USE EBPETS;

-- =========================================
-- TABLAS BASE
-- =========================================

CREATE TABLE categorias (
                            id INT AUTO_INCREMENT PRIMARY KEY,
                            nombre VARCHAR(100) NOT NULL,
                            descripcion TEXT
);

CREATE TABLE marcas (
                        id INT AUTO_INCREMENT PRIMARY KEY,
                        nombre VARCHAR(100) NOT NULL
);

CREATE TABLE roles (
                       id INT AUTO_INCREMENT PRIMARY KEY,
                       nombre VARCHAR(50) NOT NULL
);

-- =========================================
-- USUARIOS
-- =========================================

CREATE TABLE usuarios (
                          id INT AUTO_INCREMENT PRIMARY KEY,
                          nombre VARCHAR(150),
                          username VARCHAR(50) UNIQUE,
                          password_hash VARCHAR(255),
                          id_rol INT,
                          FOREIGN KEY (id_rol) REFERENCES roles(id)
);

-- =========================================
-- CLIENTES / PROVEEDORES
-- =========================================

CREATE TABLE clientes (
                          id INT AUTO_INCREMENT PRIMARY KEY,
                          nombre VARCHAR(150) NOT NULL,
                          documento VARCHAR(20),
                          telefono VARCHAR(20),
                          email VARCHAR(100)
);

CREATE TABLE proveedores (
                             id INT AUTO_INCREMENT PRIMARY KEY,
                             nombre VARCHAR(150) NOT NULL,
                             ruc varchar(20) NOT NULL,
                             telefono VARCHAR(20),
                             email VARCHAR(100)
);

-- =========================================
-- PRODUCTOS
-- =========================================

CREATE TABLE productos (
                           id INT AUTO_INCREMENT PRIMARY KEY,
                           codigo VARCHAR(50) UNIQUE NOT NULL,
                           nombre VARCHAR(150) NOT NULL,
                           id_categoria INT,
                           id_marca INT,
                           precio_venta DECIMAL(10,2) NOT NULL,
                           afecta_igv BOOLEAN DEFAULT TRUE,
                           activo BOOLEAN DEFAULT TRUE,
                           FOREIGN KEY (id_categoria) REFERENCES categorias(id),
                           FOREIGN KEY (id_marca) REFERENCES marcas(id)
);

-- =========================================
-- IMÁGENES DE PRODUCTOS
-- =========================================

CREATE TABLE producto_imagenes (
                                   id INT AUTO_INCREMENT PRIMARY KEY,
                                   id_producto INT NOT NULL,
                                   url VARCHAR(255) NOT NULL,
                                   es_principal BOOLEAN DEFAULT FALSE,
                                   FOREIGN KEY (id_producto) REFERENCES productos(id)
);

-- =========================================
-- INVENTARIO (POR LOTE)
-- =========================================

CREATE TABLE inventario (
                            id INT AUTO_INCREMENT PRIMARY KEY,
                            id_producto INT NOT NULL,
                            lote VARCHAR(50),
                            fecha_vencimiento DATE,
                            stock INT NOT NULL DEFAULT 0,
                            stock_minimo INT DEFAULT 0,
                            FOREIGN KEY (id_producto) REFERENCES productos(id)
);

-- =========================================
-- MOVIMIENTOS INVENTARIO
-- =========================================

CREATE TABLE movimientos_inventario (
                                        id INT AUTO_INCREMENT PRIMARY KEY,
                                        id_producto INT NOT NULL,
                                        tipo ENUM('ENTRADA','SALIDA','AJUSTE') NOT NULL,
                                        cantidad INT NOT NULL,
                                        motivo VARCHAR(255),
                                        fecha TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                                        FOREIGN KEY (id_producto) REFERENCES productos(id)
);

-- =========================================
-- COMPRAS
-- =========================================

CREATE TABLE compras (
                         id INT AUTO_INCREMENT PRIMARY KEY,
                         id_proveedor INT,
                         fecha TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                         total DECIMAL(10,2),
                         FOREIGN KEY (id_proveedor) REFERENCES proveedores(id)
);

CREATE TABLE detalle_compras (
                                 id INT AUTO_INCREMENT PRIMARY KEY,
                                 id_compra INT,
                                 id_producto INT,
                                 cantidad INT,
                                 precio_compra DECIMAL(10,2),
                                 lote VARCHAR(50),
                                 fecha_vencimiento DATE,
                                 FOREIGN KEY (id_compra) REFERENCES compras(id),
                                 FOREIGN KEY (id_producto) REFERENCES productos(id)
);

-- =========================================
-- VENTAS
-- =========================================

CREATE TABLE ventas (
                        id INT AUTO_INCREMENT PRIMARY KEY,
                        id_cliente INT NOT NULL,
                        id_usuario INT NOT NULL,
                        fecha TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                        subtotal DECIMAL(10,2),
                        igv DECIMAL(10,2),
                        total DECIMAL(10,2),
                        metodo_pago ENUM('EFECTIVO','YAPE'),
                        estado ENUM('PENDIENTE','PAGADO','CANCELADO') DEFAULT 'PENDIENTE',
                        FOREIGN KEY (id_cliente) REFERENCES clientes(id),
                        FOREIGN KEY (id_usuario) REFERENCES usuarios(id)
);

CREATE TABLE detalle_ventas (
                                id INT AUTO_INCREMENT PRIMARY KEY,
                                id_venta INT,
                                id_producto INT,
                                id_inventario INT,
                                cantidad INT,
                                precio_unitario DECIMAL(10,2),
                                descuento DECIMAL(10,2) DEFAULT 0,
                                total DECIMAL(10,2),
                                FOREIGN KEY (id_venta) REFERENCES ventas(id),
                                FOREIGN KEY (id_producto) REFERENCES productos(id),
                                FOREIGN KEY (id_inventario) REFERENCES inventario(id)
);

-- =========================================
-- ÍNDICES
-- =========================================

CREATE INDEX idx_producto_codigo ON productos(codigo);
CREATE INDEX idx_inventario_producto ON inventario(id_producto);
CREATE INDEX idx_ventas_fecha ON ventas(fecha);

-- =========================================
-- TABLA TEMPORAL (CARRITO)
-- =========================================

CREATE TABLE tmp_detalle_venta (
                                   id_usuario INT NOT NULL,
                                   id_producto INT NOT NULL,
                                   id_inventario INT NOT NULL,
                                   cantidad INT NOT NULL,
                                   precio_unitario DECIMAL(10,2) NOT NULL,
                                   descuento DECIMAL(10,2) DEFAULT 0,
                                   total DECIMAL(10,2) NOT NULL,
                                   FOREIGN KEY (id_usuario) REFERENCES usuarios(id),
                                   FOREIGN KEY (id_producto) REFERENCES productos(id),
                                   FOREIGN KEY (id_inventario) REFERENCES inventario(id)
);

-- =========================================
-- TRIGGERS
-- =========================================


DELIMITER $$

DROP TRIGGER IF EXISTS before_insert_detalle_ventas;
DELIMITER $$

CREATE TRIGGER before_insert_detalle_ventas
    BEFORE INSERT ON detalle_ventas
    FOR EACH ROW
BEGIN
    DECLARE v_stock INT;
    DECLARE v_fecha_venc DATE;
    DECLARE v_estado VARCHAR(20);

    -- Obtener estado de la venta
    SELECT estado
    INTO v_estado
    FROM ventas
    WHERE id = NEW.id_venta;

    -- Solo validar stock y vencimiento si está PAGADA
    IF v_estado = 'PAGADO' THEN

    SELECT stock, fecha_vencimiento
    INTO v_stock, v_fecha_venc
    FROM inventario
    WHERE id = NEW.id_inventario
        FOR UPDATE;

    IF v_stock < NEW.cantidad THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Stock insuficiente';
END IF;

IF v_fecha_venc IS NOT NULL
           AND v_fecha_venc < CURDATE() THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Producto vencido';
END IF;

END IF;
END$$

DELIMITER ;


DROP TRIGGER IF EXISTS after_insert_detalle_ventas;
DELIMITER $$

CREATE TRIGGER after_insert_detalle_ventas
    AFTER INSERT ON detalle_ventas
    FOR EACH ROW
BEGIN
    DECLARE v_estado VARCHAR(20);

    -- Obtener estado de la venta
    SELECT estado
    INTO v_estado
    FROM ventas
    WHERE id = NEW.id_venta;

    -- Descontar stock solo si está PAGADA
    IF v_estado = 'PAGADO' THEN

    UPDATE inventario
    SET stock = stock - NEW.cantidad
    WHERE id = NEW.id_inventario;

    INSERT INTO movimientos_inventario (
        id_producto,
        id_inventario,
        tipo,
        cantidad,
        motivo
    )
    VALUES (
               NEW.id_producto,
               NEW.id_inventario,
               'SALIDA',
               NEW.cantidad,
               'Venta'
           );

END IF;
END$$

DELIMITER ;


DROP TRIGGER IF EXISTS after_update_ventas;
DELIMITER $$

CREATE TRIGGER after_update_ventas
    AFTER UPDATE ON ventas
    FOR EACH ROW
BEGIN
    -- Solo cuando pasa de PENDIENTE a PAGADO
    IF OLD.estado = 'PENDIENTE' AND NEW.estado = 'PAGADO' THEN

        -- Descontar inventario por cada detalle
    UPDATE inventario i
        JOIN detalle_ventas dv ON dv.id_inventario = i.id
        SET i.stock = i.stock - dv.cantidad
    WHERE dv.id_venta = NEW.id;

    -- Registrar movimientos
    INSERT INTO movimientos_inventario (
        id_producto,
        id_inventario,
        tipo,
        cantidad,
        motivo
    )
    SELECT
        dv.id_producto,
        dv.id_inventario,
        'SALIDA',
        dv.cantidad,
        'Venta'
    FROM detalle_ventas dv
    WHERE dv.id_venta = NEW.id;

END IF;
END$$
DELIMITER ;



DELIMITER $$

CREATE TRIGGER after_insert_detalle_compras
    AFTER INSERT ON detalle_compras
    FOR EACH ROW
BEGIN
    DECLARE v_id_inventario INT;

    INSERT INTO inventario (
        id_producto,
        lote,
        fecha_vencimiento,
        stock
    )
    VALUES (
               NEW.id_producto,
               NEW.lote,
               NEW.fecha_vencimiento,
               NEW.cantidad
           );

    SET v_id_inventario = LAST_INSERT_ID();

    INSERT INTO movimientos_inventario (
        id_producto,
        id_inventario,
        tipo,
        cantidad,
        motivo
    )
    VALUES (
               NEW.id_producto,
               v_id_inventario,
               'ENTRADA',
               NEW.cantidad,
               'Compra'
           );
    END$$


    -- =========================================
-- PROCEDIMIENTO VENTA
-- =========================================

-- PROCEDIMIENTO OBSOLETO
-- NO USADO POR LA API QUARKUS

    DELIMITER $$
    CREATE PROCEDURE registrar_venta (
        IN p_id_cliente INT,
        IN p_id_usuario INT,
        IN p_metodo_pago VARCHAR(20)
    )
    BEGIN
    DECLARE v_id_venta INT;
    DECLARE v_subtotal DECIMAL(10,2);
    DECLARE v_igv DECIMAL(10,2);
    DECLARE v_total DECIMAL(10,2);

    START TRANSACTION;

    SELECT IFNULL(SUM(total),0)
    INTO v_subtotal
    FROM tmp_detalle_venta
    WHERE id_usuario = p_id_usuario;

    SET v_igv = v_subtotal * 0.18;
    SET v_total = v_subtotal + v_igv;

    INSERT INTO ventas (
        id_cliente,
        id_usuario,
        subtotal,
        igv,
        total,
        metodo_pago,
        estado
    )
    VALUES (
               p_id_cliente,
               p_id_usuario,
               v_subtotal,
               v_igv,
               v_total,
               p_metodo_pago,
               'PAGADO'
           );

    SET v_id_venta = LAST_INSERT_ID();

    INSERT INTO detalle_ventas (
        id_venta,
        id_producto,
        id_inventario,
        cantidad,
        precio_unitario,
        descuento,
        total
    )
    SELECT
        v_id_venta,
        id_producto,
        id_inventario,
        cantidad,
        precio_unitario,
        descuento,
        total
    FROM tmp_detalle_venta
    WHERE id_usuario = p_id_usuario;

    DELETE FROM tmp_detalle_venta
    WHERE id_usuario = p_id_usuario;

    COMMIT;
    END$$

    DELIMITER ;


    ALTER TABLE movimientos_inventario
        ADD COLUMN id_inventario INT,
ADD FOREIGN KEY (id_inventario) REFERENCES inventario(id);

    ALTER TABLE usuarios
        ADD COLUMN activo BOOLEAN DEFAULT TRUE,
ADD COLUMN email VARCHAR(100) UNIQUE;


