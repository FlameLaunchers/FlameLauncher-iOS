package com.bedrockk.molang.parser;

/** 컴파일용 껍데기. 실제 클래스는 Cobblemon 안에 있다. */
public interface PrefixParselet {
    com.bedrockk.molang.Expression parse(MoLangParser parser, com.bedrockk.molang.parser.tokenizer.Token token);
}
