package com.bedrockk.molang.parser.parselet;

import com.bedrockk.molang.Expression;
import com.bedrockk.molang.ast.NumberExpression;
import com.bedrockk.molang.parser.MoLangParser;
import com.bedrockk.molang.parser.PrefixParselet;
import com.bedrockk.molang.parser.tokenizer.Token;

import java.util.concurrent.ConcurrentHashMap;

/**
 * Cobblemon 이 품은 MoLang 의 숫자 파서를 **같은 숫자는 한 번만 만들게** 바꾼 것.
 *
 * <p>원래는 애니메이션 파일의 숫자마다 NumberExpression + DoubleValue + String + byte[] 를
 * 새로 만든다. 코블버스는 그게 463만 벌(약 400 MB)이고, 대부분 "0" "1.0" 같은 같은 값이다.
 * 만든 뒤에는 아무도 값을 바꾸지 않으므로 나눠 써도 된다.
 *
 * <p>{@code IosFsAgent} 가 원래 클래스의 모양을 확인한 뒤 이 클래스로 갈아 끼운다.
 */
public class NumberParselet implements PrefixParselet {

    /** 값이 유난히 많은 팩에서 표 자체가 짐이 되지 않게 막는 상한. */
    private static final int LIMIT = 1 << 18;

    private static final ConcurrentHashMap<String, NumberExpression> SHARED = new ConcurrentHashMap<>();

    @Override
    public Expression parse(MoLangParser parser, Token token) {
        String text = token.getText();
        NumberExpression known = SHARED.get(text);
        if (known != null) return known;

        NumberExpression made = new NumberExpression(Double.parseDouble(text));
        if (SHARED.size() < LIMIT) {
            NumberExpression raced = SHARED.putIfAbsent(text, made);
            if (raced != null) return raced;
        }
        return made;
    }
}
