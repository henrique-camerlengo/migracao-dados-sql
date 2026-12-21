-- De-para de produtos: produtos_origem -> layout de destino de produtos
-- Saída: codprod, descricao, status, estoque, st, tributo, vlr_custo, vlr_venda, codbarras
--
-- Regras:
--   * codprod: remove hífen e troca cada letra ou "_" do FINAL do código por 0
--     (mantém o tamanho do código). Ex.: 1003-D_ -> 100300.
--   * Duplicados: depois da limpeza, fica o primeiro registro (menor id) de cada código.
--     Códigos iguais com produtos diferentes são listados nas conferências (abaixo).
--   * descricao: espaços normalizados e maiúsculas; vazia vira 'SEM DESCRICAO'.
--   * status: A/ATIVO/1/vazio -> 1 (ativo); I/INATIVO/0/N/NAO -> 0.
--   * estoque, custo e venda: formato brasileiro (1.250,00); "R$" é removido;
--     texto inválido ou vazio vira 0; estoque negativo vira 0.
--   * st: só 'S' ou 'N'. tributo: maiúsculo; vazio vira NULL.
--   * codbarras: só dígitos, com 8, 12, 13 ou 14 posições e sem ser só zeros; senão NULL.

-- 1) View com todos os produtos já tratados (inclusive duplicados, marcados em rn)
CREATE OR REPLACE VIEW vw_produtos_limpos AS
WITH base AS (
    SELECT
        p.id,
        p.codigo AS codigo_original,
        c2.cod_base || REPEAT('0', LENGTH(c1.cod1) - LENGTH(c2.cod_base)) AS cod_final,
        COALESCE(NULLIF(UPPER(TRIM(REGEXP_REPLACE(p.descricao, '\s+', ' ', 'g'))), ''),
                 'SEM DESCRICAO') AS descricao,
        CASE WHEN UPPER(TRIM(p.situacao)) IN ('I', 'INATIVO', '0', 'N', 'NAO')
             THEN 0 ELSE 1 END AS status,
        CASE WHEN n.est_txt ~ '^-?[0-9]+(\.[0-9]+)?$'
             THEN ROUND(GREATEST(n.est_txt::numeric, 0), 2) ELSE 0.00 END AS estoque,
        CASE WHEN UPPER(TRIM(p.st)) = 'S' THEN 'S' ELSE 'N' END AS st,
        NULLIF(UPPER(TRIM(p.tributo)), '') AS tributo,
        CASE WHEN n.custo_txt ~ '^-?[0-9]+(\.[0-9]+)?$'
             THEN ROUND(n.custo_txt::numeric, 2) ELSE 0.00 END AS vlr_custo,
        CASE WHEN n.venda_txt ~ '^-?[0-9]+(\.[0-9]+)?$'
             THEN ROUND(n.venda_txt::numeric, 2) ELSE 0.00 END AS vlr_venda,
        CASE WHEN LENGTH(b.digitos) IN (8, 12, 13, 14) AND b.digitos !~ '^0+$'
             THEN b.digitos END AS codbarras
    FROM produtos_origem p
    CROSS JOIN LATERAL (SELECT REPLACE(TRIM(p.codigo), '-', '') AS cod1) c1
    CROSS JOIN LATERAL (SELECT REGEXP_REPLACE(c1.cod1, '[^0-9]+$', '') AS cod_base) c2
    CROSS JOIN LATERAL (SELECT
        REPLACE(REPLACE(REGEXP_REPLACE(COALESCE(p.estoque, ''), '[^0-9,.-]', '', 'g'), '.', ''), ',', '.') AS est_txt,
        REPLACE(REPLACE(REGEXP_REPLACE(COALESCE(p.custo,   ''), '[^0-9,.-]', '', 'g'), '.', ''), ',', '.') AS custo_txt,
        REPLACE(REPLACE(REGEXP_REPLACE(COALESCE(p.venda,   ''), '[^0-9,.-]', '', 'g'), '.', ''), ',', '.') AS venda_txt
    ) n
    CROSS JOIN LATERAL (SELECT REGEXP_REPLACE(COALESCE(p.cod_barras, ''), '[^0-9]', '', 'g') AS digitos) b
)
SELECT *,
       ROW_NUMBER() OVER (PARTITION BY cod_final ORDER BY id) AS rn
FROM base;

-- 2) Resultado final (um registro por código)
SELECT
    cod_final AS codprod,
    descricao,
    status,
    estoque,
    st,
    tributo,
    vlr_custo,
    vlr_venda,
    codbarras
FROM vw_produtos_limpos
WHERE rn = 1
ORDER BY codprod;

-- ---------------------------------------------------------------
-- CONFERÊNCIAS (rode antes de carregar no sistema novo)
-- ---------------------------------------------------------------

-- 3) Contagem origem x destino
SELECT
    (SELECT COUNT(*) FROM produtos_origem)               AS origem,
    (SELECT COUNT(*) FROM vw_produtos_limpos WHERE rn = 1) AS destino,
    (SELECT COUNT(*) FROM vw_produtos_limpos WHERE rn > 1) AS removidos;

-- 4) Códigos repetidos depois da limpeza: idêntico (pode descartar) ou em conflito (decidir)
SELECT
    cod_final,
    COUNT(*) AS qtd,
    CASE WHEN COUNT(DISTINCT descricao) = 1 THEN 'DUPLICADO IDENTICO'
         ELSE 'CODIGO EM CONFLITO' END AS situacao,
    STRING_AGG(codigo_original || ' - ' || descricao, ' | ' ORDER BY id) AS produtos
FROM vw_produtos_limpos
GROUP BY cod_final
HAVING COUNT(*) > 1
ORDER BY cod_final;

-- 5) Código de barras repetido em produtos diferentes
SELECT
    codbarras,
    STRING_AGG(cod_final || ' - ' || descricao, ' | ' ORDER BY cod_final) AS produtos
FROM vw_produtos_limpos
WHERE rn = 1 AND codbarras IS NOT NULL
GROUP BY codbarras
HAVING COUNT(*) > 1;

-- 6) Preço de venda menor que o de custo
SELECT cod_final AS codprod, descricao, vlr_custo, vlr_venda
FROM vw_produtos_limpos
WHERE rn = 1 AND vlr_venda > 0 AND vlr_venda < vlr_custo;
