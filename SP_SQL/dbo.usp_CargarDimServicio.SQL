
USE DW_HOSPITAL;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CargarDimServicio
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
              AND CD_ORI_ATE IS NOT NULL
              AND NULLIF(LTRIM(RTRIM(DS_ORI_ATE)), '') IS NOT NULL
            GROUP BY CD_ORI_ATE
            HAVING COUNT(DISTINCT LTRIM(RTRIM(DS_ORI_ATE))) > 1
        )
            THROW 51000, 'Un servicio tiene varias descripciones en staging; revise el origen antes de cargar.', 1;

        -- Obtener servicios únicos desde STAGING
        SELECT
            CD_ORI_ATE,
            MAX(LTRIM(RTRIM(DS_ORI_ATE))) AS DS_ORI_ATE
        INTO #SERVICIOS
        FROM DW_HOSPITAL_STAGING.stg.STG_ATENCIONES
        WHERE SISTEMA_ORIGEN = 'ORACLE_MV'
          AND CD_ORI_ATE IS NOT NULL
          AND NULLIF(LTRIM(RTRIM(DS_ORI_ATE)), '') IS NOT NULL
        GROUP BY CD_ORI_ATE;

        IF EXISTS
        (
            SELECT 1
            FROM #SERVICIOS S
            CROSS APPLY
            (
                SELECT COUNT(*) AS SEDES
                FROM (VALUES
                    (CASE WHEN UPPER(S.DS_ORI_ATE) LIKE '%CONDADO%' OR UPPER(S.DS_ORI_ATE) LIKE '%CONCEPCION%' THEN 1 ELSE 0 END),
                    (CASE WHEN UPPER(S.DS_ORI_ATE) LIKE '%CAYALA%' OR UPPER(S.DS_ORI_ATE) LIKE '%CARDALES%' THEN 1 ELSE 0 END),
                    (CASE WHEN UPPER(S.DS_ORI_ATE) LIKE '%XELA%' THEN 1 ELSE 0 END),
                    (CASE WHEN UPPER(S.DS_ORI_ATE) LIKE '%ESCUINTLA%' THEN 1 ELSE 0 END),
                    (CASE WHEN UPPER(S.DS_ORI_ATE) LIKE '%NARANJO%' THEN 1 ELSE 0 END),
                    (CASE WHEN UPPER(S.DS_ORI_ATE) LIKE '%VILLA HERMOSA%' THEN 1 ELSE 0 END),
                    (CASE WHEN UPPER(S.DS_ORI_ATE) LIKE '%ROOSEVELT%' THEN 1 ELSE 0 END),
                    (CASE WHEN UPPER(S.DS_ORI_ATE) LIKE '%SAN LUCAS%' THEN 1 ELSE 0 END),
                    (CASE WHEN UPPER(S.DS_ORI_ATE) LIKE '%SAN CRISTOBAL%' THEN 1 ELSE 0 END),
                    (CASE WHEN UPPER(S.DS_ORI_ATE) LIKE '%SANTA CLARA%' THEN 1 ELSE 0 END),
                    (CASE WHEN UPPER(S.DS_ORI_ATE) LIKE '%ATANASIO%' THEN 1 ELSE 0 END),
                    (CASE WHEN UPPER(S.DS_ORI_ATE) LIKE '%METRONORTE%' THEN 1 ELSE 0 END),
                    (CASE WHEN UPPER(S.DS_ORI_ATE) LIKE '%AMERICAS%' OR UPPER(S.DS_ORI_ATE) LIKE '%AMAERICAS%' THEN 1 ELSE 0 END),
                    (CASE WHEN UPPER(S.DS_ORI_ATE) LIKE '%LA QUINTA%' THEN 1 ELSE 0 END)
                ) AS COINCIDENCIAS(ENCONTRADA)
                WHERE ENCONTRADA = 1
            ) C
            WHERE C.SEDES > 1
        )
            THROW 51000, 'Un servicio coincide con varias sedes; revise su descripcion antes de cargar.', 1;

        -- Aplicar todas las reglas de clasificación una sola vez
        SELECT
            S.CD_ORI_ATE,
            S.DS_ORI_ATE,

            T.TIPO_SERVICIO,

            U.SEDE,

            CASE
                WHEN T.TIPO_SERVICIO = 'HOSPITALIZACION'
                 AND UPPER(S.DS_ORI_ATE) NOT LIKE '%HOSPITAL DE DIA%'
                    THEN 1
                ELSE 0
            END AS REQUIERE_INTERNAMIENTO,

            CASE
                WHEN UPPER(S.DS_ORI_ATE) LIKE '%BODEGA%'
                  OR UPPER(S.DS_ORI_ATE) = 'TORRE II'
                    THEN 'APOYO'

                WHEN T.TIPO_SERVICIO IN
                    ('HOSPITALIZACION', 'EMERGENCIA', 'FISIOTERAPIA')
                    THEN 'TRATAMIENTO'

                WHEN T.TIPO_SERVICIO IN ('LABORATORIO', 'RADIOLOGIA')
                    THEN 'DIAGNOSTICO'

                WHEN T.TIPO_SERVICIO = 'CONSULTA'
                    THEN 'CONSULTA'

                WHEN T.TIPO_SERVICIO = 'OTRO'
                 AND (UPPER(S.DS_ORI_ATE) LIKE '%PROCEDIMIENTOS%'
                   OR UPPER(S.DS_ORI_ATE) LIKE '%HEMODIALISIS%')
                    THEN 'TRATAMIENTO'

                ELSE 'APOYO'
            END AS CATEGORIA

        INTO #SERVICIOS_CLASIFICADOS

        FROM #SERVICIOS S

        CROSS APPLY
        (
            SELECT
                CASE
                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%BODEGA%'
                      OR UPPER(S.DS_ORI_ATE) = 'TORRE II'
                        THEN 'OTRO'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%HOSPITALIZ%'
                      OR UPPER(S.DS_ORI_ATE) LIKE '%HOSPITAL DE DIA%'
                        THEN 'HOSPITALIZACION'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%EMERGENCIA%'
                        THEN 'EMERGENCIA'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%LABORATORIO%'
                      OR UPPER(S.DS_ORI_ATE) LIKE '%LAB %'
                        THEN 'LABORATORIO'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%RADIOLOGIA%'
                      OR UPPER(S.DS_ORI_ATE) LIKE '%RAYOS X%'
                        THEN 'RADIOLOGIA'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%CONSULTA%'
                      OR UPPER(S.DS_ORI_ATE) LIKE '%CENTRO DEL DOLOR%'
                      OR UPPER(S.DS_ORI_ATE) LIKE '%CLINICA DE PERSONAL%'
                        THEN 'CONSULTA'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%FISIOTERAPIA%'
                        THEN 'FISIOTERAPIA'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%FARMACO%'
                      OR UPPER(S.DS_ORI_ATE) LIKE '%FARMACIA%'
                        THEN 'FARMACIA'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%PREVENGA%'
                      OR UPPER(S.DS_ORI_ATE) LIKE '%AMBULATORIO%'
                        THEN 'AMBULATORIO'

                    ELSE 'OTRO'
                END AS TIPO_SERVICIO
        ) T

        CROSS APPLY
        (
            SELECT
                CASE
                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%CONDADO%'
                      OR UPPER(S.DS_ORI_ATE) LIKE '%CONCEPCION%'
                        THEN 'CONDADO CONCEPCION'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%CAYALA%'
                      OR UPPER(S.DS_ORI_ATE) LIKE '%CARDALES%'
                        THEN 'CARDALES CAYALA'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%XELA%'
                        THEN 'XELA'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%ESCUINTLA%'
                        THEN 'ESCUINTLA'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%NARANJO%'
                        THEN 'NARANJO'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%VILLA HERMOSA%'
                        THEN 'VILLA HERMOSA'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%ROOSEVELT%'
                        THEN 'ROOSEVELT'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%SAN LUCAS%'
                        THEN 'SAN LUCAS'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%SAN CRISTOBAL%'
                        THEN 'SAN CRISTOBAL'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%SANTA CLARA%'
                        THEN 'SANTA CLARA'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%ATANASIO%'
                        THEN 'ATANASIO TZUL'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%METRONORTE%'
                        THEN 'METRONORTE'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%AMERICAS%'
                      OR UPPER(S.DS_ORI_ATE) LIKE '%AMAERICAS%'
                        THEN 'LAS AMERICAS'

                    WHEN UPPER(S.DS_ORI_ATE) LIKE '%LA QUINTA%'
                        THEN 'LA QUINTA'

                    ELSE 'CENTRAL'
                END AS SEDE
        ) U;

        -- Actualizar los servicios existentes, conservando su SK
        UPDATE D
        SET
            D.DS_ORI_ATE = C.DS_ORI_ATE,
            D.TIPO_SERVICIO = C.TIPO_SERVICIO,
            D.SEDE = C.SEDE,
            D.REQUIERE_INTERNAMIENTO = C.REQUIERE_INTERNAMIENTO,
            D.CATEGORIA = C.CATEGORIA,
            D.ACTIVO = 1

        FROM dbo.DIM_SERVICIO D WITH (UPDLOCK, HOLDLOCK)
        INNER JOIN #SERVICIOS_CLASIFICADOS C
            ON D.CD_ORI_ATE = C.CD_ORI_ATE;

        SET @FILAS_ACTUALIZADAS = @@ROWCOUNT;

        -- Insertar servicios nuevos ya clasificados
        INSERT INTO dbo.DIM_SERVICIO
        (
            CD_ORI_ATE,
            DS_ORI_ATE,
            TIPO_SERVICIO,
            SEDE,
            REQUIERE_INTERNAMIENTO,
            CATEGORIA,
            ACTIVO
        )
        SELECT
            C.CD_ORI_ATE,
            C.DS_ORI_ATE,
            C.TIPO_SERVICIO,
            C.SEDE,
            C.REQUIERE_INTERNAMIENTO,
            C.CATEGORIA,
            1

        FROM #SERVICIOS_CLASIFICADOS C
        WHERE NOT EXISTS
        (
            SELECT 1
            FROM dbo.DIM_SERVICIO D
            WHERE D.CD_ORI_ATE = C.CD_ORI_ATE
        );

        SET @FILAS_INSERTADAS = @@ROWCOUNT;

        DROP TABLE #SERVICIOS_CLASIFICADOS;
        DROP TABLE #SERVICIOS;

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
