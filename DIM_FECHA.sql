
-- =====================================================
-- DATA WAREHOUSE: DW_HOSPITAL
-- DIMENSION: dbo.DIM_FECHA
-- RANGO: 01/01/2026 AL 31/12/2026
-- =====================================================

-- 1. Crear la tabla si todavía no existe
IF OBJECT_ID('dbo.DIM_FECHA', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.DIM_FECHA
    (
        SK_FECHA       INT          NOT NULL,
        FECHA          DATE         NOT NULL,
        ANIO           SMALLINT     NOT NULL,
        MES            TINYINT      NOT NULL,
        NOMBRE_MES     NVARCHAR(15) NOT NULL,
        TRIMESTRE      TINYINT      NOT NULL,
        SEMANA_ANIO    TINYINT      NOT NULL,
        DIA            TINYINT      NOT NULL,
        DIA_SEMANA_NUM TINYINT      NOT NULL,
        DIA_SEMANA     NVARCHAR(15) NOT NULL,
        ES_FIN_SEMANA  BIT          NOT NULL,
        ES_FERIADO_GT  BIT          NOT NULL
            CONSTRAINT DF_DIM_FECHA_FERIADO DEFAULT (0),

        CONSTRAINT PK_DIM_FECHA PRIMARY KEY (SK_FECHA),
        CONSTRAINT UQ_DIM_FECHA_FECHA UNIQUE (FECHA)
    );
END;
GO

-- 2. Generar las fechas del año 2026
;WITH CALENDARIO AS
(
    SELECT CONVERT(DATE, '20260101', 112) AS FECHA

    UNION ALL

    SELECT DATEADD(DAY, 1, FECHA)
    FROM CALENDARIO
    WHERE FECHA < CONVERT(DATE, '20261231', 112)
)
INSERT INTO dbo.DIM_FECHA
(
    SK_FECHA,
    FECHA,
    ANIO,
    MES,
    NOMBRE_MES,
    TRIMESTRE,
    SEMANA_ANIO,
    DIA,
    DIA_SEMANA_NUM,
    DIA_SEMANA,
    ES_FIN_SEMANA,
    ES_FERIADO_GT
)
SELECT
    CONVERT(INT, CONVERT(CHAR(8), C.FECHA, 112)),
    C.FECHA,
    YEAR(C.FECHA),
    MONTH(C.FECHA),

    CASE MONTH(C.FECHA)
        WHEN 1 THEN N'Enero'
        WHEN 2 THEN N'Febrero'
        WHEN 3 THEN N'Marzo'
        WHEN 4 THEN N'Abril'
        WHEN 5 THEN N'Mayo'
        WHEN 6 THEN N'Junio'
        WHEN 7 THEN N'Julio'
        WHEN 8 THEN N'Agosto'
        WHEN 9 THEN N'Septiembre'
        WHEN 10 THEN N'Octubre'
        WHEN 11 THEN N'Noviembre'
        WHEN 12 THEN N'Diciembre'
    END,

    DATEPART(QUARTER, C.FECHA),
    DATEPART(ISO_WEEK, C.FECHA),
    DAY(C.FECHA),

    ((DATEDIFF(DAY, CONVERT(DATE, '19000101', 112), C.FECHA) % 7) + 1),

    CASE
        WHEN ((DATEDIFF(DAY, CONVERT(DATE, '19000101', 112), C.FECHA) % 7) + 1) = 1 THEN N'Lunes'
        WHEN ((DATEDIFF(DAY, CONVERT(DATE, '19000101', 112), C.FECHA) % 7) + 1) = 2 THEN N'Martes'
        WHEN ((DATEDIFF(DAY, CONVERT(DATE, '19000101', 112), C.FECHA) % 7) + 1) = 3 THEN N'Miércoles'
        WHEN ((DATEDIFF(DAY, CONVERT(DATE, '19000101', 112), C.FECHA) % 7) + 1) = 4 THEN N'Jueves'
        WHEN ((DATEDIFF(DAY, CONVERT(DATE, '19000101', 112), C.FECHA) % 7) + 1) = 5 THEN N'Viernes'
        WHEN ((DATEDIFF(DAY, CONVERT(DATE, '19000101', 112), C.FECHA) % 7) + 1) = 6 THEN N'Sábado'
        ELSE N'Domingo'
    END,

    CASE
        WHEN ((DATEDIFF(DAY, CONVERT(DATE, '19000101', 112), C.FECHA) % 7) + 1) IN (6, 7)
            THEN 1
        ELSE 0
    END,

    0
FROM CALENDARIO C
WHERE NOT EXISTS
(
    SELECT 1
    FROM dbo.DIM_FECHA D
    WHERE D.FECHA = C.FECHA
)
OPTION (MAXRECURSION 400);
GO

-- 3. Verificar la dimensión
SELECT
    COUNT(*) AS TOTAL_FECHAS,
    MIN(FECHA) AS FECHA_INICIAL,
    MAX(FECHA) AS FECHA_FINAL,
    SUM(CONVERT(INT, ES_FIN_SEMANA)) AS DIAS_FIN_SEMANA
FROM dbo.DIM_FECHA;
GO

-- 4. Revisar una muestra
SELECT TOP 15 *
FROM dbo.DIM_FECHA
ORDER BY FECHA;
GO
