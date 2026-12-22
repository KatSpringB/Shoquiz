#!/bin/sh
##############################################################################
# Shoquiz Runner using jq (POSIX sh compatible)
##############################################################################

QUIZ_DIR="/Library/Application Support/Shoquiz"

# Check quiz directory
if [ ! -d "$QUIZ_DIR" ]; then
    printf "Directory does not exist: %s\n" "$QUIZ_DIR"
    exit 1
fi

# Check that jq exists
if ! command -v jq >/dev/null 2>&1; then
    printf "jq is required to run this script.\n"
    exit 1
fi

##############################################################################
# List quiz files safely
##############################################################################
i=1
printf "Found quiz files:\n"
while IFS= read -r f; do
    printf " [%d] %s\n" "$i" "$f"
    FILES[$i]="$f"
    i=$((i+1))
done <<EOF
$(find "$QUIZ_DIR" -type f \( -name "*.shoquiz" -o -name "*.shoquizn" \) 2>/dev/null)
EOF

if [ "${#FILES[@]}" -eq 0 ]; then
    printf "No quiz files found.\n"
    exit 1
fi

printf "\nChoose a file number: "
read CHOICE
CHOSEN_FILE="${FILES[$CHOICE]}"
[ ! -f "$CHOSEN_FILE" ] && { printf "Invalid choice.\n"; exit 1; }

printf "\nLoading: %s\n\n" "$CHOSEN_FILE"

##############################################################################
# Extract questions using jq
# Format: key|prompt1~prompt2|typed_answer|check1~check2|wrong1~wrong2
##############################################################################
QUESTIONS="/tmp/shoquiz_questions.$$"
rm -f "$QUESTIONS"

jq -r '
.questions | to_entries[] |
"\(.key)|\(.value.prompts // [] | join("~"))|\(.value.answers // [] | join("~"))|\(.value.checkanswers // [] | join("~"))|\(.value.wronganswers // [] | join("~"))"
' "$CHOSEN_FILE" > "$QUESTIONS"

##############################################################################
# Mode selection
##############################################################################
printf "Choose mode:\n 1) Study Mode\nMode: "
read MODE

##############################################################################
# Study Mode
##############################################################################
if [ "$MODE" = "1" ]; then
    printf "\n--- STUDY MODE ---\n"
    while IFS='|' read -r Q P A C W; do
        printf "\nQuestion: %s\n" "$Q"
        [ -n "$P" ] && printf " Prompts: %s\n" "$(echo "$P" | tr '~' '\n')"
        [ -n "$A" ] && printf " Typed Answer: %s\n" "$A"
        [ -n "$C" ] && printf " Correct choices: %s\n" "$(echo "$C" | tr '~' '\n')"
        [ -n "$W" ] && printf " Wrong choices: %s\n" "$(echo "$W" | tr '~' '\n')"
    done < "$QUESTIONS"
    rm -f "$QUESTIONS"
    exit 0
fi

##############################################################################
# Quiz Mode
##############################################################################
# if [ "$MODE" = "2" ]; then
#     # Indicate that the quiz mode has started
#     printf "\n--- QUIZ MODE ---\n"
#
#     # Read each line from the questions file, splitting by '|'
#     while IFS='|' read -r Q P A C W; do
#         # Print the question
#         printf "\nQuestion: %s\n" "$Q"
#
#         # Print any prompts (P), converting '~' to newlines
#         [ -n "$P" ] && printf "%s\n" "$(echo "$P" | tr '~' '\n')"
#
#         if [ -n "$A" ] && [ "$A" != "[]" ]; then
#             # If a typed answer is defined, prompt the user
#             printf "Your answer: "
#             read USER
#             # Store the correct answer(s)
#             CORRECT="$A"
#
#         elif [ -n "$C" ]; then
#             # If multiple choice options are defined
#             CHOICES=""
#             IFS=$'\n'  # Split choices by newline
#             j=1
#             for c in $(echo "$C~$W" | tr '~' '\n'); do
#                 # Display each choice with a number
#                 printf " %d) %s\n" "$j" "$c"
#                 # Accumulate choices in a string
#                 CHOICES="$CHOICES|$c"
#                 j=$((j+1))
#             done
#             IFS=$' \t\n'  # Reset IFS
#
#             # Prompt user to choose a number for the answer
#             printf "Choose number: "
#             read NUM
#             USER=$(echo "$CHOICES" | tr '|' '\n' | sed -n "${NUM}p")
#             CORRECT="$C"
#
#         else
#             # No answers defined
#             printf "No answer defined for this question. Skipping.\n"
#             continue
#         fi
#
#         # Check correctness (multi-word safe)
#         GOOD=0
#         IFS=$'\n'
#         for c in $(echo "$CORRECT" | tr '~' '\n'); do
#             [ "$USER" = "$c" ] && GOOD=1
#         done
#         IFS=$' \t\n'
#
#         # Print result
#         [ $GOOD -eq 1 ] && printf "Correct\n" || printf "Wrong (correct: %s)\n" "$(echo "$CORRECT" | tr '~' ', ')"
#
#     done < "$QUESTIONS"

    rm -f "$QUESTIONS"
    exit 0
fi

printf "Invalid mode.\n"
exit 1