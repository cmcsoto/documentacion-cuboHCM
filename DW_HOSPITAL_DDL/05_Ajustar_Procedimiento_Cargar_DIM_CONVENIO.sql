/*
    Actualiza dbo.usp_CargarDimConvenio en DW_HOSPITAL.
    Normaliza espacios repetidos en los nombres antes de verificar conflictos
    y cargar la dimension. No modifica staging.

    Este archivo define el procedimiento; no lo ejecuta.
    Los nombres realmente distintos para un mismo codigo siguen causando error.
*/
USE [DW_HOSPITAL];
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

        SELECT DISTINCT
            CD_CONVENIO,
            LTRIM(RTRIM(NM_CONVENIO)) AS NM_CONVENIO
        INTO #NOMBRES_CONVENIO
        FROM DW_HOSPITAL_STAGING.stg.STG_ATENCIONES
        WHERE SISTEMA_ORIGEN = 'ORACLE_MV'
          AND CD_CONVENIO IS NOT NULL
          AND NULLIF(LTRIM(RTRIM(NM_CONVENIO)), '') IS NOT NULL;

        WHILE EXISTS (SELECT 1 FROM #NOMBRES_CONVENIO WHERE NM_CONVENIO LIKE N'%  %')
        BEGIN
            UPDATE #NOMBRES_CONVENIO
            SET NM_CONVENIO = REPLACE(NM_CONVENIO, N'  ', N' ')
            WHERE NM_CONVENIO LIKE N'%  %';
        END;

        IF EXISTS
        (
            SELECT 1
            FROM #NOMBRES_CONVENIO
            GROUP BY CD_CONVENIO
            HAVING COUNT(DISTINCT NM_CONVENIO) > 1
        )
            THROW 51000, 'Un convenio tiene varios nombres en staging; revise el origen antes de cargar.', 1;

        SELECT
            CD_CONVENIO,
            MAX(NM_CONVENIO) AS NM_CONVENIO
        INTO #CONVENIOS
        FROM #NOMBRES_CONVENIO
        GROUP BY CD_CONVENIO;

        UPDATE D
        SET
            D.NM_CONVENIO = C.NM_CONVENIO,
            D.TIPO_CONVENIO =
                CASE
                    WHEN C.CD_CONVENIO = 3 THEN 'PARTICULAR'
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
            CASE WHEN C.CD_CONVENIO = 3 THEN 'PARTICULAR' ELSE 'SEGURO_MEDICO' END,
            CASE WHEN C.CD_CONVENIO = 3 THEN 1 ELSE 0 END,
            CASE WHEN C.CD_CONVENIO <> 3 THEN 1 ELSE 0 END,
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
        DROP TABLE #NOMBRES_CONVENIO;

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
