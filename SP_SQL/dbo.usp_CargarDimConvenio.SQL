
USE DW_HOSPITAL;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CargarDimConvenio
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @FILAS_INSERTADAS INT = 0;
    DECLARE @FILAS_ACTUALIZADAS INT = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF EXISTS
        (
            SELECT 1
            FROM DW_HOSPITAL_STAGING.stg.STG_ATENCIONES
            WHERE SISTEMA_ORIGEN = 'ORACLE_MV'
              AND CD_CONVENIO IS NOT NULL
              AND NULLIF(LTRIM(RTRIM(NM_CONVENIO)), '') IS NOT NULL
            GROUP BY CD_CONVENIO
            HAVING COUNT(DISTINCT LTRIM(RTRIM(NM_CONVENIO))) > 1
        )
            THROW 51000, 'Un convenio tiene varios nombres en staging; revise el origen antes de cargar.', 1;

        SELECT
            CD_CONVENIO,
            MAX(LTRIM(RTRIM(NM_CONVENIO))) AS NM_CONVENIO
        INTO #CONVENIOS
        FROM DW_HOSPITAL_STAGING.stg.STG_ATENCIONES
        WHERE SISTEMA_ORIGEN = 'ORACLE_MV'
          AND CD_CONVENIO IS NOT NULL
          AND NULLIF(LTRIM(RTRIM(NM_CONVENIO)), '') IS NOT NULL
        GROUP BY CD_CONVENIO;

        -- Actualizar convenios existentes sin modificar su SK
        UPDATE D
        SET
            D.NM_CONVENIO = C.NM_CONVENIO,

            D.TIPO_CONVENIO =
                CASE
                    WHEN C.CD_CONVENIO = 3
                        THEN 'PARTICULAR'
                    ELSE 'SEGURO_MEDICO'
                END,

            D.ES_PARTICULAR =
                CASE
                    WHEN C.CD_CONVENIO = 3 THEN 1
                    ELSE 0
                END,

            D.ES_SEGURO =
                CASE
                    WHEN C.CD_CONVENIO <> 3 THEN 1
                    ELSE 0
                END,

            D.PAIS_ORIGEN =
                CASE
                    WHEN UPPER(C.NM_CONVENIO) LIKE '%BUPA%'
                      OR UPPER(C.NM_CONVENIO) LIKE '%PAN-AMERICAN%'
                        THEN 'Internacional'
                    ELSE 'Guatemala'
                END,

            D.ACTIVO = 1

        FROM dbo.DIM_CONVENIO D WITH (UPDLOCK, HOLDLOCK)
        INNER JOIN #CONVENIOS C
            ON D.CD_CONVENIO = C.CD_CONVENIO;

        SET @FILAS_ACTUALIZADAS = @@ROWCOUNT;

        -- Insertar solamente los convenios nuevos
        INSERT INTO dbo.DIM_CONVENIO
        (
            CD_CONVENIO,
            NM_CONVENIO,
            TIPO_CONVENIO,
            ES_PARTICULAR,
            ES_SEGURO,
            PAIS_ORIGEN,
            ACTIVO
        )
        SELECT
            C.CD_CONVENIO,
            C.NM_CONVENIO,

            CASE
                WHEN C.CD_CONVENIO = 3
                    THEN 'PARTICULAR'
                ELSE 'SEGURO_MEDICO'
            END,

            CASE
                WHEN C.CD_CONVENIO = 3 THEN 1
                ELSE 0
            END,

            CASE
                WHEN C.CD_CONVENIO <> 3 THEN 1
                ELSE 0
            END,

            CASE
                WHEN UPPER(C.NM_CONVENIO) LIKE '%BUPA%'
                  OR UPPER(C.NM_CONVENIO) LIKE '%PAN-AMERICAN%'
                    THEN 'Internacional'
                ELSE 'Guatemala'
            END,

            1

        FROM #CONVENIOS C
        WHERE NOT EXISTS
        (
            SELECT 1
            FROM dbo.DIM_CONVENIO D
            WHERE D.CD_CONVENIO = C.CD_CONVENIO
        );

        SET @FILAS_INSERTADAS = @@ROWCOUNT;

        DROP TABLE #CONVENIOS;

        COMMIT TRANSACTION;

        SELECT
            'OK' AS ESTADO,
            @FILAS_ACTUALIZADAS AS FILAS_ACTUALIZADAS,
            @FILAS_INSERTADAS AS FILAS_INSERTADAS;

    END TRY
    BEGIN CATCH

        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        THROW;

    END CATCH
END;
GO
