ins_tree() {
    local file path prefix root="" data tree='{}'

    for file in ./\!*.yml; do
        [[ -f "$file" ]] || continue

        path="${file#./!}"
        path="${path%.yml}"
        prefix="${path%%.*}"

        # Проверяем единственность корня
        if [[ -z "$root" ]]; then
            root="$prefix"
        elif [[ "$root" != "$prefix" ]]; then
            echo "ins: multiple roots: $root, $prefix" >&2
            return 1
        fi

        # Читаем YAML
        data=$(yq '.' "$file") || return 1

        # Объединяем структуры, сохраняя корень
        tree=$(
            jq --arg path "$path" --argjson data "$data" '
                ($path | split(".")) as $p |
                setpath($p; ((getpath($p) // {}) * $data))
            ' <<< "$tree"
        ) || return 1
    done

    if [[ -z "$root" ]]; then
        echo "ins: no configuration files found" >&2
        return 1
    fi

    printf '%s\n' "$tree"
}

ins() {
    local path="${1:-}"
    local tree root value type

    tree=$(ins_tree) || return 1

    # Без аргументов выводим полное дерево
    if [[ -z "$path" ]]; then
        yq -y '.' <<< "$tree"
        return
    fi

    # Определяем корень и дополняем путь
    root=$(jq -r 'keys[0]' <<< "$tree") || return 1
    path="$root.$path"

    # Получаем значение
    value=$(jq --arg path "$path" \
        'getpath($path | split("."))' <<< "$tree") || return 1

    type=$(jq -r 'type' <<< "$value")

    case "$type" in
        object|array)
            yq -y '.' <<< "$value"
            ;;
        null)
            echo "ins: path not found: $path" >&2
            return 1
            ;;
        *)
            value=$(jq -r '.' <<< "$value")

            if [[ ".$path." == *.cmd.* ]]; then
                eval "$value"
            else
                printf '%s\n' "$value"
            fi
            ;;
    esac
}
