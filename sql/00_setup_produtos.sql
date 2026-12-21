-- Cria a tabela de origem de produtos (tudo como texto, igual a um legado "sujo")
DROP VIEW  IF EXISTS vw_produtos_limpos;
DROP TABLE IF EXISTS produtos_origem;

CREATE TABLE produtos_origem (
    id          integer,
    codigo      text,
    descricao   text,
    situacao    text,
    estoque     text,
    st          text,
    tributo     text,
    custo       text,
    venda       text,
    cod_barras  text
);

-- Carga no psql (rode a partir da raiz do repositório):
-- \copy produtos_origem FROM 'dados_exemplo/produtos_origem.csv' WITH (FORMAT csv, HEADER true, DELIMITER ';', ENCODING 'UTF8')
--
-- No DBeaver: botão direito na tabela > Importar dados > CSV
-- (delimitador ';', cabeçalho ligado, encoding UTF-8).
