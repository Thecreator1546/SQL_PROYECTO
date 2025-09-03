-- ===========================================================
--  PROYECTO: Observador Escolar Virtual (IES / PYMEs)
--  DBMS: MariaDB 10.4.32 (XAMPP)
--  OBJETIVO: Crear esquema 3FN, poblar datos, optimizar índices
--  CODIFICACIÓN: utf8mb4 / COLLATE utf8mb4_spanish_ci
--  ZONA HORARIA SESIÓN: -05:00 (Bogotá / Lima / Quito)
-- ===========================================================

-- -----------------------------------------------------------
-- 1) Parámetros de sesión seguros y zona horaria
-- -----------------------------------------------------------
SET SESSION sql_mode = 'STRICT_TRANS_TABLES,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION'; -- Fuerza validaciones comunes
SET SESSION time_zone = '-05:00'; -- Ajusta zona horaria a -05:00 como se solicita

-- -----------------------------------------------------------
-- 2) Crear base de datos si no existe y usarla
-- -----------------------------------------------------------
CREATE DATABASE IF NOT EXISTS observador_escolar
  /*!40100 DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_spanish_ci */ -- Asegura soporte tildes y ñ
  /*!80016 DEFAULT ENCRYPTION='N' */; -- Metadato (ignorado si no aplica)
-- Comentario: Se verifica existencia y se define codificación por defecto

USE observador_escolar; -- Cambia el contexto a la base de datos creada

-- -----------------------------------------------------------
-- 3) Tablas de soporte (catálogos y seguridad)
-- -----------------------------------------------------------

-- 3.1) Instituciones (colegios/entidades)
CREATE TABLE IF NOT EXISTS institution ( -- Crea la tabla si no existe
    institution_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK única autoincremental
    name VARCHAR(120) NOT NULL, -- Nombre de la institución
    code VARCHAR(30) NOT NULL, -- Código interno o MEN
    default_timezone VARCHAR(40) NOT NULL DEFAULT '-05:00', -- Zona horaria por defecto para la institución
    locale VARCHAR(10) NOT NULL DEFAULT 'es_CO', -- Región/idioma
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Marca de creación
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, -- Marca de actualización
    UNIQUE KEY ux_institution_code (code) -- Garantiza que no se repitan códigos
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Motor e intercalación recomendados

-- 3.2) Usuarios del sistema (docentes, admins, etc.)
CREATE TABLE IF NOT EXISTS user ( -- Usuarios autenticables
    user_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK usuario
    institution_id BIGINT UNSIGNED NOT NULL, -- FK a institución (1:N)
    email VARCHAR(190) NOT NULL, -- Correo único por institución
    password_hash VARCHAR(255) NOT NULL, -- Hash seguro (no guardar claves planas)
    first_name VARCHAR(80) NOT NULL, -- Nombre
    last_name VARCHAR(120) NOT NULL, -- Apellidos
    document_type VARCHAR(20) NOT NULL, -- Tipo de documento (CC, TI, CE, etc.)
    document_number VARCHAR(30) NOT NULL, -- Número de documento
    phone VARCHAR(30) NULL, -- Teléfono opcional
    status ENUM('ACTIVO','INACTIVO','BLOQUEADO') NOT NULL DEFAULT 'ACTIVO', -- Estado de cuenta
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Creación
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, -- Actualización
    CONSTRAINT fk_user_institution -- Nombre de la llave foránea
      FOREIGN KEY (institution_id) REFERENCES institution (institution_id) -- Relación 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Prohíbe borrado en cascada
    UNIQUE KEY ux_user_email_inst (institution_id, email), -- Evita emails duplicados en la misma institución
    UNIQUE KEY ux_user_document_inst (institution_id, document_type, document_number) -- Evita duplicidad documental
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Configuración de tabla

-- 3.3) Roles (catálogo)
CREATE TABLE IF NOT EXISTS role ( -- Catálogo de roles
    role_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK rol
    code VARCHAR(50) NOT NULL, -- Código técnico (ADMIN, DOCENTE, ACUDIENTE)
    name VARCHAR(80) NOT NULL, -- Nombre visible
    UNIQUE KEY ux_role_code (code) -- Garantiza unicidad del código
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Ajuste de colación

-- 3.4) Permisos (catálogo granular)
CREATE TABLE IF NOT EXISTS permission ( -- Catálogo de permisos
    permission_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK permiso
    code VARCHAR(80) NOT NULL, -- Código técnico (p.ej. OBSERVATION_CREATE)
    description VARCHAR(200) NOT NULL, -- Descripción del permiso
    UNIQUE KEY ux_permission_code (code) -- Unicidad del permiso
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- 3.5) Relación N:M entre roles y permisos
CREATE TABLE IF NOT EXISTS role_permission ( -- Asignación permisos a roles
    role_id BIGINT UNSIGNED NOT NULL, -- FK a role
    permission_id BIGINT UNSIGNED NOT NULL, -- FK a permission
    PRIMARY KEY (role_id, permission_id), -- PK compuesta para N:M
    CONSTRAINT fk_roleperm_role FOREIGN KEY (role_id) REFERENCES role (role_id) -- 1:N desde role
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    CONSTRAINT fk_roleperm_perm FOREIGN KEY (permission_id) REFERENCES permission (permission_id) -- 1:N desde permission
      ON DELETE RESTRICT ON UPDATE RESTRICT -- Sin cascada
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- 3.6) Relación N:M entre usuarios y roles
CREATE TABLE IF NOT EXISTS user_role ( -- Asignación de roles a usuarios
    user_id BIGINT UNSIGNED NOT NULL, -- FK user
    role_id BIGINT UNSIGNED NOT NULL, -- FK role
    PRIMARY KEY (user_id, role_id), -- PK compuesta
    CONSTRAINT fk_userrole_user FOREIGN KEY (user_id) REFERENCES user (user_id) -- 1:N desde user
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    CONSTRAINT fk_userrole_role FOREIGN KEY (role_id) REFERENCES role (role_id) -- 1:N desde role
      ON DELETE RESTRICT ON UPDATE RESTRICT -- Sin cascada
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- -----------------------------------------------------------
-- 4) Núcleo académico: estudiantes, acudientes, cursos
-- -----------------------------------------------------------

-- 4.1) Estudiantes
CREATE TABLE IF NOT EXISTS student ( -- Tabla de estudiantes
    student_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK estudiante
    institution_id BIGINT UNSIGNED NOT NULL, -- FK institución
    first_name VARCHAR(80) NOT NULL, -- Nombre
    last_name VARCHAR(120) NOT NULL, -- Apellidos
    document_type VARCHAR(20) NOT NULL, -- Tipo doc
    document_number VARCHAR(30) NOT NULL, -- Número doc
    birth_date DATE NULL, -- Fecha de nacimiento
    grade VARCHAR(20) NULL, -- Grado principal (referencial)
    status ENUM('MATRICULADO','RETIRADO','EGRESADO') NOT NULL DEFAULT 'MATRICULADO', -- Estado académico
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Creación
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, -- Actualización
    CONSTRAINT fk_student_institution FOREIGN KEY (institution_id) REFERENCES institution (institution_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    UNIQUE KEY ux_student_document_inst (institution_id, document_type, document_number), -- Evita duplicidad
    KEY ix_student_name (last_name, first_name) -- Índice para búsquedas por nombre
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- 4.2) Acudientes / Padres
CREATE TABLE IF NOT EXISTS guardian ( -- Tabla de acudientes
    guardian_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK acudiente
    institution_id BIGINT UNSIGNED NOT NULL, -- FK institución
    first_name VARCHAR(80) NOT NULL, -- Nombre
    last_name VARCHAR(120) NOT NULL, -- Apellidos
    email VARCHAR(190) NOT NULL, -- Email de contacto
    phone VARCHAR(30) NULL, -- Teléfono
    document_type VARCHAR(20) NOT NULL, -- Tipo doc
    document_number VARCHAR(30) NOT NULL, -- Número doc
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Creación
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, -- Actualización
    CONSTRAINT fk_guardian_institution FOREIGN KEY (institution_id) REFERENCES institution (institution_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    UNIQUE KEY ux_guardian_document_inst (institution_id, document_type, document_number), -- Unicidad documental
    UNIQUE KEY ux_guardian_email_inst (institution_id, email) -- Email único por institución
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- 4.3) Relación N:M estudiante–acudiente
CREATE TABLE IF NOT EXISTS student_guardian ( -- Vinculación alumnos-acudientes
    student_id BIGINT UNSIGNED NOT NULL, -- FK estudiante
    guardian_id BIGINT UNSIGNED NOT NULL, -- FK acudiente
    relationship VARCHAR(40) NOT NULL, -- Parentesco (madre, padre, tutor)
    is_primary TINYINT(1) NOT NULL DEFAULT 0, -- Indica acudiente principal
    PRIMARY KEY (student_id, guardian_id), -- PK compuesta N:M
    CONSTRAINT fk_studguard_student FOREIGN KEY (student_id) REFERENCES student (student_id) -- 1:N desde student
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    CONSTRAINT fk_studguard_guardian FOREIGN KEY (guardian_id) REFERENCES guardian (guardian_id) -- 1:N desde guardian
      ON DELETE RESTRICT ON UPDATE RESTRICT -- Sin cascada
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- 4.4) Cursos/Grupos
CREATE TABLE IF NOT EXISTS course ( -- Tabla de cursos o grupos
    course_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK curso
    institution_id BIGINT UNSIGNED NOT NULL, -- FK institución
    name VARCHAR(80) NOT NULL, -- Nombre (p.ej. 8A)
    grade VARCHAR(20) NOT NULL, -- Grado (p.ej. 8°)
    year SMALLINT UNSIGNED NOT NULL, -- Año lectivo
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Creación
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, -- Actualización
    CONSTRAINT fk_course_institution FOREIGN KEY (institution_id) REFERENCES institution (institution_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    UNIQUE KEY ux_course_inst_name_year (institution_id, name, year), -- Evita duplicados por año
    KEY ix_course_grade_year (grade, year) -- Índice de consultas comunes
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- 4.5) Matrículas (N:M normalizada como 1:N + 1:N)
CREATE TABLE IF NOT EXISTS enrollment ( -- Matrículas de estudiantes en cursos
    enrollment_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK matrícula
    student_id BIGINT UNSIGNED NOT NULL, -- FK estudiante
    course_id BIGINT UNSIGNED NOT NULL, -- FK curso
    start_date DATE NOT NULL, -- Fecha inicio
    end_date DATE NULL, -- Fecha fin (si aplica)
    status ENUM('ACTIVA','RETIRADA','FINALIZADA') NOT NULL DEFAULT 'ACTIVA', -- Estado
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Creación
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, -- Actualización
    CONSTRAINT fk_enroll_student FOREIGN KEY (student_id) REFERENCES student (student_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    CONSTRAINT fk_enroll_course FOREIGN KEY (course_id) REFERENCES course (course_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    UNIQUE KEY ux_enroll_unique (student_id, course_id, start_date) -- Evita duplicidad temporal
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- -----------------------------------------------------------
-- 5) Observaciones, categorías, severidad, adjuntos y avisos
-- -----------------------------------------------------------

-- 5.1) Catálogo de categorías de observación
CREATE TABLE IF NOT EXISTS observation_category ( -- Catálogo categorías
    category_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK categoría
    name VARCHAR(80) NOT NULL, -- Nombre
    description VARCHAR(200) NULL, -- Descripción
    UNIQUE KEY ux_obscat_name (name) -- Unicidad por nombre
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- 5.2) Catálogo de severidad
CREATE TABLE IF NOT EXISTS observation_severity ( -- Catálogo severidades
    severity_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK severidad
    code VARCHAR(20) NOT NULL, -- Código (BAJA, MEDIA, ALTA)
    level TINYINT UNSIGNED NOT NULL, -- Nivel numérico (1..n)
    UNIQUE KEY ux_obssev_code (code), -- Unicidad del código
    UNIQUE KEY ux_obssev_level (level) -- Unicidad del nivel
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- 5.3) Observaciones (hechos registrados por docentes)
CREATE TABLE IF NOT EXISTS observation ( -- Tabla de observaciones
    observation_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK observación
    student_id BIGINT UNSIGNED NOT NULL, -- FK estudiante
    teacher_id BIGINT UNSIGNED NOT NULL, -- FK usuario (docente)
    category_id BIGINT UNSIGNED NOT NULL, -- FK categoría
    severity_id BIGINT UNSIGNED NOT NULL, -- FK severidad
    title VARCHAR(120) NOT NULL, -- Título breve
    detail TEXT NOT NULL, -- Detalle de la observación
    observed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Momento observado
    status ENUM('ABIERTA','EN_SEGUIMIENTO','CERRADA') NOT NULL DEFAULT 'ABIERTA', -- Estado
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Creación
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, -- Actualización
    CONSTRAINT fk_obs_student FOREIGN KEY (student_id) REFERENCES student (student_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    CONSTRAINT fk_obs_teacher FOREIGN KEY (teacher_id) REFERENCES user (user_id) -- 1:N (docente emisor)
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    CONSTRAINT fk_obs_category FOREIGN KEY (category_id) REFERENCES observation_category (category_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    CONSTRAINT fk_obs_severity FOREIGN KEY (severity_id) REFERENCES observation_severity (severity_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    KEY ix_obs_student (student_id, observed_at), -- Búsqueda por estudiante/fecha
    KEY ix_obs_teacher (teacher_id, observed_at) -- Búsqueda por docente/fecha
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- 5.4) Adjuntos de observaciones
CREATE TABLE IF NOT EXISTS observation_attachment ( -- Archivos asociados
    attachment_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK adjunto
    observation_id BIGINT UNSIGNED NOT NULL, -- FK observación
    file_name VARCHAR(200) NOT NULL, -- Nombre del archivo
    storage_path VARCHAR(400) NOT NULL, -- Ruta o URL de almacenamiento
    mime_type VARCHAR(100) NOT NULL, -- Tipo MIME
    uploaded_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Momento de carga
    CONSTRAINT fk_obsatt_observation FOREIGN KEY (observation_id) REFERENCES observation (observation_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    KEY ix_obsatt_obs (observation_id) -- Índice por FK
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- 5.5) Notificaciones a acudientes por observación
CREATE TABLE IF NOT EXISTS notification ( -- Avisos enviados
    notification_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK notificación
    observation_id BIGINT UNSIGNED NOT NULL, -- FK observación
    recipient_guardian_id BIGINT UNSIGNED NOT NULL, -- FK acudiente destino
    channel ENUM('EMAIL','SMS','APP') NOT NULL, -- Canal de envío
    sent_at TIMESTAMP NULL, -- Fecha/hora de envío
    status ENUM('PENDIENTE','ENVIADA','FALLIDA') NOT NULL DEFAULT 'PENDIENTE', -- Estado de envío
    CONSTRAINT fk_notif_obs FOREIGN KEY (observation_id) REFERENCES observation (observation_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    CONSTRAINT fk_notif_guardian FOREIGN KEY (recipient_guardian_id) REFERENCES guardian (guardian_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    UNIQUE KEY ux_notif_unique (observation_id, recipient_guardian_id, channel) -- Evita duplicados por canal
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- 5.6) Acuses de lectura/enterado
CREATE TABLE IF NOT EXISTS acknowledgement ( -- Confirmaciones de lectura
    acknowledgement_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK acuse
    notification_id BIGINT UNSIGNED NOT NULL, -- FK notificación
    guardian_id BIGINT UNSIGNED NOT NULL, -- FK acudiente que confirma
    acknowledged_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Momento del acuse
    comments VARCHAR(250) NULL, -- Comentario opcional
    CONSTRAINT fk_ack_notif FOREIGN KEY (notification_id) REFERENCES notification (notification_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    CONSTRAINT fk_ack_guardian FOREIGN KEY (guardian_id) REFERENCES guardian (guardian_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    UNIQUE KEY ux_ack_unique (notification_id, guardian_id) -- Evita acuses duplicados
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- -----------------------------------------------------------
-- 6) PQRS (Peticiones, Quejas, Reclamos y Sugerencias)
-- -----------------------------------------------------------
CREATE TABLE IF NOT EXISTS pqrs ( -- Radicación de PQRS
    pqrs_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK PQRS
    institution_id BIGINT UNSIGNED NOT NULL, -- FK institución
    student_id BIGINT UNSIGNED NULL, -- FK estudiante (opcional)
    guardian_id BIGINT UNSIGNED NULL, -- FK acudiente (opcional)
    created_by_user_id BIGINT UNSIGNED NULL, -- FK usuario creador (opcional)
    category ENUM('PETICION','QUEJA','RECLAMO','SUGERENCIA') NOT NULL, -- Categoría
    subject VARCHAR(150) NOT NULL, -- Asunto
    message TEXT NOT NULL, -- Mensaje
    status ENUM('ABIERTA','EN_PROCESO','CERRADA') NOT NULL DEFAULT 'ABIERTA', -- Estado
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Creación
    closed_at TIMESTAMP NULL, -- Cierre
    CONSTRAINT fk_pqrs_institution FOREIGN KEY (institution_id) REFERENCES institution (institution_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    CONSTRAINT fk_pqrs_student FOREIGN KEY (student_id) REFERENCES student (student_id) -- N:1 opcional
      ON DELETE SET NULL ON UPDATE RESTRICT, -- Si borran alumno, conserva historial (NULL)
    CONSTRAINT fk_pqrs_guardian FOREIGN KEY (guardian_id) REFERENCES guardian (guardian_id) -- N:1 opcional
      ON DELETE SET NULL ON UPDATE RESTRICT, -- Si borran acudiente, conserva historial (NULL)
    CONSTRAINT fk_pqrs_user FOREIGN KEY (created_by_user_id) REFERENCES user (user_id) -- N:1 opcional
      ON DELETE SET NULL ON UPDATE RESTRICT, -- Si borran usuario, conserva historial (NULL)
    KEY ix_pqrs_status_created (status, created_at) -- Índice de tramitación
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- -----------------------------------------------------------
-- 7) Documentos y auditoría
-- -----------------------------------------------------------

-- 7.1) Documentos (gestión básica)
CREATE TABLE IF NOT EXISTS document ( -- Repositorio de documentos
    document_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK documento
    institution_id BIGINT UNSIGNED NOT NULL, -- FK institución
    owner_user_id BIGINT UNSIGNED NULL, -- FK usuario propietario (opcional)
    title VARCHAR(150) NOT NULL, -- Título
    description VARCHAR(250) NULL, -- Descripción
    storage_path VARCHAR(400) NOT NULL, -- Ruta/URL
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Creación
    CONSTRAINT fk_doc_institution FOREIGN KEY (institution_id) REFERENCES institution (institution_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    CONSTRAINT fk_doc_owner FOREIGN KEY (owner_user_id) REFERENCES user (user_id) -- N:1 opcional
      ON DELETE SET NULL ON UPDATE RESTRICT, -- Mantiene registro si se borra usuario
    KEY ix_doc_title (title) -- Búsqueda por título
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- 7.2) Auditoría de acciones
CREATE TABLE IF NOT EXISTS audit_log ( -- Bitácora de eventos
    audit_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY, -- PK auditoría
    institution_id BIGINT UNSIGNED NOT NULL, -- FK institución
    user_id BIGINT UNSIGNED NULL, -- FK usuario (opcional, sistemas pueden dejar NULL)
    action VARCHAR(60) NOT NULL, -- Acción (CREATE, UPDATE, DELETE, LOGIN, etc.)
    entity_name VARCHAR(60) NOT NULL, -- Entidad afectada (tabla)
    entity_id BIGINT UNSIGNED NULL, -- Id del registro afectado
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, -- Momento del evento
    ip_address VARCHAR(45) NULL, -- IP origen (IPv4/IPv6)
    CONSTRAINT fk_audit_institution FOREIGN KEY (institution_id) REFERENCES institution (institution_id) -- 1:N
      ON DELETE RESTRICT ON UPDATE RESTRICT, -- Sin cascada
    CONSTRAINT fk_audit_user FOREIGN KEY (user_id) REFERENCES user (user_id) -- N:1 opcional
      ON DELETE SET NULL ON UPDATE RESTRICT, -- Preserva trazabilidad
    KEY ix_audit_entity (entity_name, entity_id, created_at), -- Índice de inspección por entidad
    KEY ix_audit_user (user_id, created_at) -- Índice por usuario/fecha
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_spanish_ci; -- Config

-- -----------------------------------------------------------
-- 8) Datos de ejemplo (semillas) para verificación
-- -----------------------------------------------------------

-- 8.1) Institución
INSERT INTO institution (name, code, default_timezone, locale) -- Inserta institución demo
VALUES ('Institución Educativa Modelo', 'IEM-001', '-05:00', 'es_CO'); -- Valores de ejemplo

-- 8.2) Roles
INSERT INTO role (code, name) VALUES ('ADMIN','Administrador'); -- Rol admin
INSERT INTO role (code, name) VALUES ('DOCENTE','Docente'); -- Rol docente
INSERT INTO role (code, name) VALUES ('ACUDIENTE','Acudiente'); -- Rol acudiente

-- 8.3) Permisos (muestra mínima)
INSERT INTO permission (code, description) VALUES ('OBSERVATION_CREATE','Crear observaciones'); -- Permiso crear
INSERT INTO permission (code, description) VALUES ('OBSERVATION_READ','Ver observaciones'); -- Permiso leer
INSERT INTO permission (code, description) VALUES ('OBSERVATION_NOTIFY','Notificar observaciones'); -- Permiso notificar

-- 8.4) Mapear permisos a roles
INSERT INTO role_permission (role_id, permission_id) -- Asigna permisos a ADMIN
SELECT r.role_id, p.permission_id FROM role r, permission p
WHERE r.code='ADMIN' AND p.code IN ('OBSERVATION_CREATE','OBSERVATION_READ','OBSERVATION_NOTIFY'); -- Todos los permisos

INSERT INTO role_permission (role_id, permission_id) -- Asigna permisos a DOCENTE
SELECT r.role_id, p.permission_id FROM role r, permission p
WHERE r.code='DOCENTE' AND p.code IN ('OBSERVATION_CREATE','OBSERVATION_READ'); -- Permisos docentes

INSERT INTO role_permission (role_id, permission_id) -- Asigna permisos a ACUDIENTE
SELECT r.role_id, p.permission_id FROM role r, permission p
WHERE r.code='ACUDIENTE' AND p.code IN ('OBSERVATION_READ'); -- Solo lectura

-- 8.5) Usuarios (admin y docente)
INSERT INTO user (institution_id, email, password_hash, first_name, last_name, document_type, document_number, phone, status) -- Crea admin
VALUES (1, 'admin@iem.edu.co', '$2y$10$hashdemostracion', 'Ana', 'García', 'CC', '10000001', '3001234567', 'ACTIVO'); -- Demo hash

INSERT INTO user (institution_id, email, password_hash, first_name, last_name, document_type, document_number, phone, status) -- Crea docente
VALUES (1, 'docente@iem.edu.co', '$2y$10$hashdemostracion', 'Luis', 'Pérez', 'CC', '10000002', '3009876543', 'ACTIVO'); -- Demo hash

-- 8.6) Asignar roles a usuarios
INSERT INTO user_role (user_id, role_id) -- Admin -> ADMIN
SELECT u.user_id, r.role_id FROM user u JOIN role r ON r.code='ADMIN' WHERE u.email='admin@iem.edu.co'; -- Mapeo admin

INSERT INTO user_role (user_id, role_id) -- Docente -> DOCENTE
SELECT u.user_id, r.role_id FROM user u JOIN role r ON r.code='DOCENTE' WHERE u.email='docente@iem.edu.co'; -- Mapeo docente

-- 8.7) Estudiantes
INSERT INTO student (institution_id, first_name, last_name, document_type, document_number, birth_date, grade, status) -- Estudiante 1
VALUES (1, 'María', 'López', 'TI', '20000001', '2010-04-15', '8°', 'MATRICULADO'); -- Fila ejemplo

INSERT INTO student (institution_id, first_name, last_name, document_type, document_number, birth_date, grade, status) -- Estudiante 2
VALUES (1, 'Carlos', 'Ramírez', 'TI', '20000002', '2011-08-20', '7°', 'MATRICULADO'); -- Fila ejemplo

-- 8.8) Acudientes
INSERT INTO guardian (institution_id, first_name, last_name, email, phone, document_type, document_number) -- Madre María
VALUES (1, 'Elena', 'López', 'elena.lopez@example.com', '3112223344', 'CC', '30000001'); -- Fila ejemplo

INSERT INTO guardian (institution_id, first_name, last_name, email, phone, document_type, document_number) -- Padre Carlos
VALUES (1, 'Jorge', 'Ramírez', 'jorge.ramirez@example.com', '3125556677', 'CC', '30000002'); -- Fila ejemplo

-- 8.9) Vínculos estudiante–acudiente
INSERT INTO student_guardian (student_id, guardian_id, relationship, is_primary) -- Madre principal de María
VALUES (1, 1, 'MADRE', 1); -- Relación N:M

INSERT INTO student_guardian (student_id, guardian_id, relationship, is_primary) -- Padre de Carlos (no principal)
VALUES (2, 2, 'PADRE', 0); -- Relación N:M

-- 8.10) Cursos y matrículas
INSERT INTO course (institution_id, name, grade, year) -- Curso 8A 2025
VALUES (1, '8A', '8°', 2025); -- Curso ejemplo

INSERT INTO enrollment (student_id, course_id, start_date, end_date, status) -- María en 8A
VALUES (1, 1, '2025-01-20', NULL, 'ACTIVA'); -- Matrícula ejemplo

-- 8.11) Catálogos de observación
INSERT INTO observation_category (name, description) -- Categoría disciplina
VALUES ('Disciplina', 'Asuntos de convivencia y disciplina escolar'); -- Catálogo ejemplo
INSERT INTO observation_category (name, description) -- Categoría desempeño
VALUES ('Desempeño', 'Rendimiento académico y participación'); -- Catálogo ejemplo

INSERT INTO observation_severity (code, level) VALUES ('BAJA',1); -- Severidad baja
INSERT INTO observation_severity (code, level) VALUES ('MEDIA',2); -- Severidad media
INSERT INTO observation_severity (code, level) VALUES ('ALTA',3); -- Severidad alta

-- 8.12) Observación registrada por docente
INSERT INTO observation (student_id, teacher_id, category_id, severity_id, title, detail, observed_at, status) -- Observación demo
VALUES (1, 2, 1, 2, 'Interrupciones en clase', 'La estudiante interrumpe repetidamente la explicación.', NOW(), 'ABIERTA'); -- Ejemplo

-- 8.13) Adjunto de observación
INSERT INTO observation_attachment (observation_id, file_name, storage_path, mime_type, uploaded_at) -- Evidencia adjunta
VALUES (1, 'captura.png', '/evidencias/obs_1/captura.png', 'image/png', NOW()); -- Fila ejemplo

-- 8.14) Notificación y acuse al acudiente
INSERT INTO notification (observation_id, recipient_guardian_id, channel, sent_at, status) -- Aviso por email
VALUES (1, 1, 'EMAIL', NOW(), 'ENVIADA'); -- Notifica a madre

INSERT INTO acknowledgement (notification_id, guardian_id, acknowledged_at, comments) -- Acuse de lectura
VALUES (1, 1, NOW(), 'Recibido. Revisaremos con María.'); -- Confirmación

-- 8.15) PQRS de ejemplo
INSERT INTO pqrs (institution_id, student_id, guardian_id, created_by_user_id, category, subject, message, status, created_at, closed_at) -- Radicación demo
VALUES (1, 1, 1, 2, 'PETICION', 'Solicitud de reunión', 'Solicito reunión para tratar el tema de interrupciones.', 'EN_PROCESO', NOW(), NULL); -- PQRS

-- 8.16) Documento de ejemplo
INSERT INTO document (institution_id, owner_user_id, title, description, storage_path, created_at) -- Documento demo
VALUES (1, 2, 'Protocolo de Convivencia', 'Versión 2025 aprobada', '/docs/protocolo_convivencia_2025.pdf', NOW()); -- Archivo

-- 8.17) Auditoría mínima
INSERT INTO audit_log (institution_id, user_id, action, entity_name, entity_id, created_at, ip_address) -- Evento demo
VALUES (1, 2, 'CREATE', 'observation', 1, NOW(), '192.0.2.10'); -- Registra acción

-- -----------------------------------------------------------
-- 9) Vistas útiles (consultas frecuentes)
-- -----------------------------------------------------------

CREATE OR REPLACE VIEW vw_observations_summary AS -- Vista resumen
SELECT
    o.observation_id, -- Id de observación
    s.first_name AS student_name, -- Nombre estudiante
    s.last_name  AS student_lastname, -- Apellido estudiante
    u.first_name AS teacher_name, -- Nombre docente
    u.last_name  AS teacher_lastname, -- Apellido docente
    oc.name AS category, -- Categoría
    os.code AS severity, -- Severidad
    o.title, -- Título
    o.observed_at, -- Fecha observada
    o.status -- Estado
FROM observation o -- Tabla principal
JOIN student s ON s.student_id = o.student_id -- Relación 1:N
JOIN user u ON u.user_id = o.teacher_id -- Relación 1:N
JOIN observation_category oc ON oc.category_id = o.category_id -- Relación 1:N
JOIN observation_severity os ON os.severity_id = o.severity_id; -- Relación 1:N

-- -----------------------------------------------------------
-- 10) Recomendaciones de rendimiento (no ejecutable)
-- -----------------------------------------------------------
-- * Usar consultas con filtros por índices creados (ej. observed_at, status).
-- * Evitar SELECT * en producción; seleccionar columnas necesarias.
-- * Revisar planes de ejecución con EXPLAIN para consultas críticas.
-- * Mantener VARCHAR con longitudes razonables para reducir memoria.
-- * Preferir TIMESTAMP para auditoría temporal y zona horaria consistente.
-- * Mantener InnoDB y habilitar file_per_table para aislar IO por tabla.
-- * Programar VACUUM/OPTIMIZE ocasional en tablas con alta rotación.

-- -----------------------------------------------------------
-- 11) Mapa de relaciones (resumen final)
-- -----------------------------------------------------------
/*
TIPOS DE RELACIÓN Y CAMPOS CLAVE:

1) 1:N
   - institution(institution_id) → user.institution_id
   - institution(institution_id) → student.institution_id
   - institution(institution_id) → guardian.institution_id
   - institution(institution_id) → course.institution_id
   - institution(institution_id) → pqrs.institution_id
   - institution(institution_id) → audit_log.institution_id
   - institution(institution_id) → document.institution_id
   - user(user_id) → user_role.user_id
   - role(role_id) → user_role.role_id
   - role(role_id) → role_permission.role_id
   - permission(permission_id) → role_permission.permission_id
   - student(student_id) → enrollment.student_id
   - course(course_id) → enrollment.course_id
   - student(student_id) → observation.student_id
   - user(user_id) → observation.teacher_id
   - observation_category(category_id) → observation.category_id
   - observation_severity(severity_id) → observation.severity_id
   - observation(observation_id) → observation_attachment.observation_id
   - observation(observation_id) → notification.observation_id
   - guardian(guardian_id) → notification.recipient_guardian_id
   - notification(notification_id) → acknowledgement.notification_id
   - guardian(guardian_id) → acknowledgement.guardian_id
   - user(user_id) → audit_log.user_id (opcional)
   - user(user_id) → document.owner_user_id (opcional)

2) N:M
   - user ↔ role (tabla puente user_role: PK(user_id, role_id))
   - student ↔ guardian (tabla puente student_guardian: PK(student_id, guardian_id))
   - role ↔ permission (tabla puente role_permission: PK(role_id, permission_id))

3) N:1 opcional (implementado con FK NULLABLE y SET NULL)
   - pqrs.student_id → student.student_id
   - pqrs.guardian_id → guardian.guardian_id
   - pqrs.created_by_user_id → user.user_id

POLÍTICA DE INTEGRIDAD REFERENCIAL:
   - ON DELETE RESTRICT (o SET NULL donde corresponde)
   - ON UPDATE RESTRICT
   - No se usa ON DELETE CASCADE por política solicitada.
*/
