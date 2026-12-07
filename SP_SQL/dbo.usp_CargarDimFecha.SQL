
USE DW_HOSPITAL;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CargarDimFecha
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @FECHA_INICIO DATE =
        DATEFROMPARTS(YEAR(GETDATE()), 1, 1);

    DECLARE @FECHA_FIN DATE =
        DATEFROMPARTS(YEAR(GETDATE()) + 1, 12, 31);

    DECLARE @FILAS_INSERTADAS INT = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        ;WITH CALENDARIO AS
        (
            SELECT @FECHA_INICIO AS FECHA

            UNION ALL

            SELECT DATEADD(DAY, 1, FECHA)
            FROM CALENDARIO
            WHERE FECHA < @FECHA_FIN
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

            ((DATEDIFF(DAY, CONVERT(DATE, '19000101', 112),
                C.FECHA) % 7) + 1),

            CASE
                WHEN DATEPART(WEEKDAY, C.FECHA) = 1
                    THEN N'Lunes'
                WHEN DATEPART(WEEKDAY, C.FECHA) = 2
                    THEN N'Martes'
                WHEN DATEPART(WEEKDAY, C.FECHA) = 3
                    THEN N'Miércoles'
                WHEN DATEPART(WEEKDAY, C.FECHA) = 4
                    THEN N'Jueves'
                WHEN DATEPART(WEEKDAY, C.FECHA) = 5
                    THEN N'Viernes'
                WHEN DATEPART(WEEKDAY, C.FECHA) = 6
                    THEN N'Sábado'
                ELSE N'Domingo'
            END,

            CASE
                WHEN ((DATEDIFF(DAY,
                    CONVERT(DATE, '19000101', 112),
                    C.FECHA) % 7) + 1) IN (6, 7)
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
        OPTION (MAXRECURSION 0);

        SET @FILAS_INSERTADAS = @@ROWCOUNT;

        COMMIT TRANSACTION;

        SELECT
            'OK' AS ESTADO,
            @FILAS_INSERTADAS AS FILAS_INSERTADAS,
            @FECHA_INICIO AS FECHA_INICIO,
            @FECHA_FIN AS FECHA_FIN;

    END TRY
    BEGIN CATCH

        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        THROW;

    END CATCH
END;
GO


USE DW_HOSPITAL;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CargarDimFecha
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @FECHA_INICIO DATE =
        DATEFROMPARTS(YEAR(GETDATE()), 1, 1);

    DECLARE @FECHA_FIN DATE =
        DATEFROMPARTS(YEAR(GETDATE()) + 1, 12, 31);

    DECLARE @FILAS_INSERTADAS INT = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        ;WITH CALENDARIO AS
        (
            SELECT @FECHA_INICIO AS FECHA

            UNION ALL

            SELECT DATEADD(DAY, 1, FECHA)
            FROM CALENDARIO
            WHERE FECHA < @FECHA_FIN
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

            CASE ((DATEDIFF(DAY, CONVERT(DATE, '19000101', 112), C.FECHA) % 7) + 1)
                WHEN 1 THEN N'Lunes'
                WHEN 2 THEN N'Martes'
                WHEN 3 THEN N'Miércoles'
                WHEN 4 THEN N'Jueves'
                WHEN 5 THEN N'Viernes'
                WHEN 6 THEN N'Sábado'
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
        OPTION (MAXRECURSION 0);

        SET @FILAS_INSERTADAS = @@ROWCOUNT;

        COMMIT TRANSACTION;

        SELECT
            'OK' AS ESTADO,
            @FILAS_INSERTADAS AS FILAS_INSERTADAS,
            @FECHA_INICIO AS FECHA_INICIO,
            @FECHA_FIN AS FECHA_FIN;

    END TRY
    BEGIN CATCH

        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        THROW;

    END CATCH
END;
GO
