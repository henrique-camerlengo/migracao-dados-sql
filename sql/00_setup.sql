-- Cria a tabela de origem (tudo como texto, igual a um legado "sujo")
DROP TABLE IF EXISTS clientes_origem;

CREATE TABLE clientes_origem (
    id            integer,
    nome          text,
    razao_social  text,
    pessoa        text,
    cpf_cnpj      text,
    rg_ie         text,
    data_nasc     text,
    sexo          text,
    cep           text,
    bairro        text,
    cidade        text,
    uf            text,
    tel1          text,
    tel2          text,
    fax           text,
    celular       text
);

-- Carga no psql (rode a partir da raiz do repositório):
-- \copy clientes_origem FROM 'dados_exemplo/clientes_origem.csv' WITH (FORMAT csv, HEADER true, DELIMITER ';', ENCODING 'UTF8')
--
-- No DBeaver: botão direito na tabela > Importar dados > CSV
-- (delimitador ';', cabeçalho ligado, encoding UTF-8).
